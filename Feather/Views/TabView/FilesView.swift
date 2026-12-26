//
//  FilesView.swift
//  Feather
//

import SwiftUI
import NimbleViews
import UniformTypeIdentifiers
import Zip

/// 文件页顶部资源分类
enum FileCategory: String, CaseIterable, Identifiable {
    case all
    case app
    case zip
    case dylib
    case sources

    var id: String { rawValue }

    /// 顶部展示的分类（不含内部使用的 all）
    static var allCases: [FileCategory] {
        [.app, .zip, .dylib, .sources]
    }

    var title: String {
        switch self {
        case .all:      return "全部"
        case .app:      return "App"
        case .zip:      return "Zip"
        case .dylib:    return "动态库"
        case .sources:  return "软件源"
        }
    }

    /// 需要在高亮的下划线分类
    var isFileCategory: Bool {
        switch self {
        case .app, .zip, .dylib: return true
        default: return false
        }
    }

    var fileExtensions: [String] {
        switch self {
        case .app:      return ["ipa", "tipa"]
        case .zip:      return ["zip", "7z", "rar", "tar", "gz", "tgz", "xz", "bz2"]
        case .dylib:    return ["dylib", "deb", "so", "framework"]
        default:        return []
        }
    }

    var emptyTitle: String {
        switch self {
        case .app:      return "暂无 IPA"
        case .zip:      return "暂无压缩包"
        case .dylib:    return "暂无动态库"
        default:        return "暂无内容"
        }
    }

    var emptyMessage: String {
        switch self {
        case .app:      return "在设置中导入 IPA 后将显示在这里"
        case .zip:      return "导入压缩包后将显示在这里"
        case .dylib:    return "导入动态库后将显示在这里"
        default:        return ""
        }
    }
}

struct FilesView: View {
    @State private var _category: FileCategory = .app
    @Environment(\.colorScheme) private var colorScheme
    private let _rootURL = URL.documentsDirectory.appendingPathComponent("Downloads", isDirectory: true)

    var body: some View {
        NBNavigationView("") {
            VStack(spacing: 0) {
                _categoryBar()
                switch _category {
                case .all:
                    FilesBrowserView(url: _rootURL)
                case .app:
                    FilesBrowserView(url: _rootURL, kind: .app)
                case .zip:
                    FilesBrowserView(url: _rootURL, kind: .zip)
                case .dylib:
                    FilesBrowserView(url: _rootURL, kind: .dylib)
                case .sources:
                    SourcesView(embedded: true)
                }
            }
        }
    }

    // MARK: - Category Bar
    @ViewBuilder
    private func _categoryBar() -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 22) {
                ForEach(FileCategory.allCases) { category in
                    VStack(spacing: 6) {
                        Text(category.title)
                            .font(.system(size: 16, weight: _category == category ? .bold : .regular))
                            .foregroundColor(_category == category ? .red : Color(UIColor.secondaryLabel))
                        Rectangle()
                            .fill(_category == category ? Color.red : Color.clear)
                            .frame(height: 2)
                            .clipShape(Capsule())
                    }
                    .contentShape(Rectangle())
                    .onTapGesture {
                        withAnimation(.easeInOut(duration: 0.15)) {
                            _category = category
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
        }
        .frame(height: 44)
    }
}

// MARK: - Browser
private struct FilesBrowserView: View {
    let url: URL
    var kind: FileCategory = .all
    @State private var items: [FileEntry] = []
    @State private var query: String = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    private var isRoot: Bool { url.standardizedFileURL.path == URL.documentsDirectory.appendingPathComponent("Downloads", isDirectory: true).standardizedFileURL.path }
    @State private var sortKey: SortKey = .name
    @State private var isEditing: Bool = false
    @State private var selectedPaths: Set<String> = []
    @State private var activePickerProxy: DocumentPickerProxy?
    @State private var showingTextEditor: Bool = false
    @State private var selectedTextFile: FileEntry?
    @State private var showingImagePreview: Bool = false
    @State private var selectedImageFile: FileEntry?
    @State private var showingVideoPlayer: Bool = false
    @State private var selectedVideoFile: FileEntry?
    @State private var showingFileInfo: Bool = false
    @State private var selectedInfoFile: FileEntry?
    @State private var showingCompressDialog: Bool = false
    @State private var selectedCompressFiles: [FileEntry] = []
    
    var body: some View {
        VStack(spacing: 8) {
            _searchBar()
            List(filteredItems, id: \.path) { entry in
                if entry.isDirectory {
                    Group {
                        if isEditing {
                            FileRow(entry: entry, isEditing: isEditing, checked: selectedPaths.contains(entry.path))
                                .contentShape(Rectangle())
                                .onTapGesture { _toggleSelect(entry) }
                        } else {
                            NavigationLink(destination: FilesBrowserView(url: entry.url, kind: kind)) {
                                FileRow(entry: entry, isEditing: isEditing, checked: false)
                            }
                        }
                    }
                } else {
                    FileRow(entry: entry, isEditing: isEditing, checked: selectedPaths.contains(entry.path))
                        .contentShape(Rectangle())
                        .onTapGesture {
                            if isEditing { 
                                _toggleSelect(entry) 
                            } else {
                                _showFileMenu(entry)
                            }
                        }
                        .contextMenu {
                            // 文件预览功能
                            if entry.isImageFile {
                                Button("预览图片", systemImage: "photo") { 
                                    selectedImageFile = entry
                                    showingImagePreview = true
                                }
                                Divider()
                            }
                            
                            if entry.isVideoFile {
                                Button("播放视频", systemImage: "play.rectangle") { 
                                    selectedVideoFile = entry
                                    showingVideoPlayer = true
                                }
                                Divider()
                            }
                            
                            // 文本文件编辑功能
                            if entry.isTextFile {
                                Button("查看/编辑", systemImage: "doc.text") { 
                                    selectedTextFile = entry
                                    showingTextEditor = true
                                }
                                Divider()
                            }
                            
                            // 文件信息
                            Button("文件信息", systemImage: "info.circle") { 
                                selectedInfoFile = entry
                                showingFileInfo = true
                            }
                            Divider()
                            
                            if entry.url.pathExtension.lowercased() == "ipa" {
                                Button("导入应用库", systemImage: "plus.circle") { _importToLibrary(entry) }
                                Divider()
                            }
                            
                            // 证书文件导入功能
                            if entry.url.pathExtension.lowercased() == "p12" {
                                Button(.localized("Import Certificate Library"), systemImage: "checkmark.seal") { _importCertificate(entry) }
                                Divider()
                            }
                            
                            if entry.url.pathExtension.lowercased() == "mobileprovision" {
                                Button(.localized("Import Provisioning File"), systemImage: "doc.text") { _importProvision(entry) }
                                Divider()
                            }
                            
                            Button("重命名", systemImage: "pencil") { _rename(entry) }
                            Button("分享", systemImage: "square.and.arrow.up") { _share(entry) }
                            if entry.isArchive {
                                Button("解压", systemImage: "tray.and.arrow.down") { _unarchive(entry) }
                            }
                            
                            // 压缩功能
                            Button("压缩", systemImage: "doc.zipper") { 
                                selectedCompressFiles = [entry]
                                showingCompressDialog = true
                            }
                            
                            Divider()
                            Button("删除", systemImage: "trash", role: .destructive) { _delete(entry) }
                        }
                }
            }
            .listStyle(.plain)
            .overlay {
                if filteredItems.isEmpty {
                    _emptyState()
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .safeAreaInset(edge: .top) { _topBar() }
        .safeAreaInset(edge: .bottom) { _bottomBar() }
        .onAppear(perform: load)
        .navigationBarBackButtonHidden(true)
        .toolbar(isEditing ? .hidden : .visible, for: .tabBar)
        .sheet(isPresented: $showingTextEditor) {
            if let textFile = selectedTextFile {
                TextEditorView(fileURL: textFile.url)
            }
        }
        .sheet(isPresented: $showingImagePreview) {
            if let imageFile = selectedImageFile {
                ImagePreviewView(fileURL: imageFile.url)
            }
        }
        .sheet(isPresented: $showingVideoPlayer) {
            if let videoFile = selectedVideoFile {
                VideoPlayerView(fileURL: videoFile.url)
            }
        }
        .sheet(isPresented: $showingFileInfo) {
            if let infoFile = selectedInfoFile {
                FileInfoView(fileEntry: infoFile)
            }
        }
        .sheet(isPresented: $showingCompressDialog) {
            CompressDialogView(files: selectedCompressFiles) {
                load()
            }
        }
    }
    
    private var filteredItems: [FileEntry] {
        var list = items
        // 分类过滤：目录始终展示，文件按所属分类的扩展名过滤
        let exts = kind.fileExtensions
        if !exts.isEmpty {
            list = list.filter { $0.isDirectory || exts.contains($0.url.pathExtension.lowercased()) }
        }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return list }
        return list.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }
    
    @ViewBuilder private func _topBar() -> some View {
        ZStack {
            (isRoot ? Color.clear : (colorScheme == .dark ? Color(.systemGray6) : Color(red: 0.25, green: 0.77, blue: 0.97)))
                .ignoresSafeArea(edges: isRoot ? Edge.Set() : .top)
            // Centered title（根目录由顶部分类栏承载，这里不再显示标题）
            if !isRoot {
                Text(url.lastPathComponent.isEmpty ? .localized("Files") : url.lastPathComponent)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 16)
            }
            // Leading/back and trailing actions overlay
            HStack {
                if !isRoot {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                }
                Spacer()
                if isEditing {
                    Button("完成") { _toggleEdit() }
                        .foregroundColor(isRoot ? Color.primary : .white)
                        .font(.system(size: 18, weight: .semibold))
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                } else {
                    Menu {
                        Button("选择") { _toggleEdit() }
                        Button("导入") { _import() }
                        Button("新建文件夹") { _makeFolder() }
                        Button("新建文件") { _makeFile() }
                        Divider()
                        Button("名字") { sortKey = .name; load() }
                        Button("时间") { sortKey = .date; load() }
                        Button("种类") { sortKey = .kind; load() }
                    } label: {
                        Image(systemName: "ellipsis")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundColor(isRoot ? Color.primary : .white)
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(height: isRoot ? 40 : 56)
    }
    
    @ViewBuilder private func _emptyState() -> some View {
        VStack(spacing: 10) {
            Image(systemName: kind == .zip ? "doc.zipper" : (kind == .dylib ? "shippingbox" : "tray"))
                .font(.system(size: 44, weight: .light))
                .foregroundColor(Color(UIColor.tertiaryLabel))
            Text(kind.emptyTitle)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color(UIColor.secondaryLabel))
            Text(kind.emptyMessage)
                .font(.system(size: 14))
                .foregroundColor(Color(UIColor.tertiaryLabel))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.bottom, 60)
        .allowsHitTesting(false)
    }

    @ViewBuilder private func _searchBar() -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(.secondary)
            TextField(.localized("搜索"), text: $query)
                .textFieldStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(UIColor.systemGray6)))
    }
    
    private func load() {
        let fm = FileManager.default
        guard let urls = try? fm.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey], options: [.skipsHiddenFiles]) else { return }
        var list = urls.map { FileEntry(url: $0) }
        switch sortKey {
        case .name: list.sort(by: FileEntry.sorter)
        case .date:
            list.sort {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory && !$1.isDirectory }
                return ($0.date ?? .distantPast) > ($1.date ?? .distantPast)
            }
        case .kind:
            list.sort {
                if $0.isDirectory != $1.isDirectory { return $0.isDirectory && !$1.isDirectory }
                return $0.url.pathExtension.lowercased() < $1.url.pathExtension.lowercased()
            }
        }
        items = list
    }

    private func _rename(_ entry: FileEntry) {
        let oldURL = entry.url
        let base = oldURL.deletingPathExtension().lastPathComponent
        var newName = base
        let alert = UIAlertController(title: "重命名", message: entry.name, preferredStyle: .alert)
        alert.addTextField { $0.text = base }
        alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: .localized("OK"), style: .default) { _ in
            newName = alert.textFields?.first?.text ?? base
            var target = oldURL.deletingLastPathComponent().appendingPathComponent(newName)
            if !entry.isDirectory { target.appendPathExtension(oldURL.pathExtension) }
            try? FileManager.default.moveItem(at: oldURL, to: target)
            load()
        })
        UIApplication.topViewController()?.present(alert, animated: true)
    }

    private func _delete(_ entry: FileEntry) {
        try? FileManager.default.removeItem(at: entry.url)
        load()
    }

    private func _share(_ entry: FileEntry) {
        let vc = UIActivityViewController(activityItems: [entry.url], applicationActivities: nil)
        UIApplication.topViewController()?.present(vc, animated: true)
    }

    private func _unarchive(_ entry: FileEntry) {
        Task {
            do {
                let fileURL = entry.url
                let fileExtension = fileURL.pathExtension.lowercased()
                
                // 创建解压目录，使用唯一名称避免冲突
                let baseName = fileURL.deletingPathExtension().lastPathComponent
                let parentDir = fileURL.deletingLastPathComponent()
                let extractionDir = _getUniqueDirectoryURL(parentDir: parentDir, baseName: baseName + "_extracted")
                
                try FileManager.default.createDirectory(at: extractionDir, withIntermediateDirectories: true)
                
                if fileExtension == "zip" || fileExtension == "ipa" || fileExtension == "tipa" {
                    // 使用Zip库解压
                    if fileExtension == "ipa" {
                        Zip.addCustomFileExtension("ipa")
                    }
                    if fileExtension == "tipa" {
                        Zip.addCustomFileExtension("tipa")
                    }
                    
                    try Zip.unzipFile(fileURL, destination: extractionDir, overwrite: true, password: nil)
                } else {
                    // 对于其他压缩格式，使用现有的extractFile函数
                    var tempFile = fileURL
                    try extractFile(at: &tempFile)
                    
                    // 如果解压后是目录，移动到目标位置
                    if FileManager.default.fileExists(atPath: tempFile.path) {
                        if FileManager.default.fileExists(atPath: extractionDir.path) {
                            try FileManager.default.removeItem(at: extractionDir)
                        }
                        try FileManager.default.moveItem(at: tempFile, to: extractionDir)
                    }
                }
                
                await MainActor.run {
                    load()
                }
            } catch {
                print("解压错误: \(error)")
            }
        }
    }
    
    private func _install(_ entry: FileEntry) {
        // 安装IPA文件到设备
        let alert = UIAlertController(title: "安装应用", message: "是否要安装 \(entry.name)？", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "安装", style: .default) { _ in
            self._performInstall(entry)
        })
        UIApplication.topViewController()?.present(alert, animated: true)
    }
    
    private func _performInstall(_ entry: FileEntry) {
        // 显示安装进度
        let progressAlert = UIAlertController(title: "正在安装", message: "请稍候...", preferredStyle: .alert)
        UIApplication.topViewController()?.present(progressAlert, animated: true)
        
        // 使用FR.handlePackageFile来处理IPA文件安装
        FR.handlePackageFile(entry.url) { error in
            DispatchQueue.main.async {
                progressAlert.dismiss(animated: true) {
                    if let error = error {
                        let errorAlert = UIAlertController(title: "安装失败", message: "安装过程中出现错误：\(error.localizedDescription)", preferredStyle: .alert)
                        errorAlert.addAction(UIAlertAction(title: "确定", style: .default))
                        UIApplication.topViewController()?.present(errorAlert, animated: true)
                    } else {
                        let successAlert = UIAlertController(title: "安装成功", message: "应用已成功安装到设备", preferredStyle: .alert)
                        successAlert.addAction(UIAlertAction(title: "确定", style: .default))
                        UIApplication.topViewController()?.present(successAlert, animated: true)
                    }
                }
            }
        }
    }
    
    private func _importToLibrary(_ entry: FileEntry) {
        // 导入IPA文件到应用库
        let alert = UIAlertController(title: "导入应用库", message: "是否要将 \(entry.name) 导入到应用库？", preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        alert.addAction(UIAlertAction(title: "导入", style: .default) { _ in
            self._performImport(entry)
        })
        UIApplication.topViewController()?.present(alert, animated: true)
    }
    
    private func _performImport(_ entry: FileEntry) {
        // 显示导入进度
        let progressAlert = UIAlertController(title: "正在导入", message: "请稍候...", preferredStyle: .alert)
        UIApplication.topViewController()?.present(progressAlert, animated: true)
        
        Task {
            do {
                // 创建AppFileHandler来处理IPA文件
                let handler = AppFileHandler(file: entry.url)
                
                // 复制文件到临时目录
                try await handler.copy()
                
                // 解压IPA文件
                try await handler.extract()
                
                // 移动文件到正确位置
                try await handler.move()
                
                // 添加到数据库
                try await handler.addToDatabase()
                
                // 清理临时文件
                try await handler.clean()
                
                await MainActor.run {
                    progressAlert.dismiss(animated: true) {
                        let successAlert = UIAlertController(title: "导入成功", message: "应用已成功导入到应用库", preferredStyle: .alert)
                        successAlert.addAction(UIAlertAction(title: "确定", style: .default))
                        UIApplication.topViewController()?.present(successAlert, animated: true)
                    }
                }
            } catch {
                await MainActor.run {
                    progressAlert.dismiss(animated: true) {
                        let errorAlert = UIAlertController(title: "导入失败", message: "导入过程中出现错误：\(error.localizedDescription)", preferredStyle: .alert)
                        errorAlert.addAction(UIAlertAction(title: "确定", style: .default))
                        UIApplication.topViewController()?.present(errorAlert, animated: true)
                    }
                }
            }
        }
    }
    
    private func _showFileMenu(_ entry: FileEntry) {
        let alert = UIAlertController(title: entry.name, message: nil, preferredStyle: .actionSheet)
        
        // 文本文件编辑菜单（新增功能）
        if entry.isTextFile {
            alert.addAction(UIAlertAction(title: "查看/编辑", style: .default) { _ in
                self.selectedTextFile = entry
                self.showingTextEditor = true
            })
        }
        
        // IPA文件专用菜单（只保留导入应用库和删除）
        if entry.url.pathExtension.lowercased() == "ipa" {
            alert.addAction(UIAlertAction(title: "导入应用库", style: .default) { _ in
                self._importToLibrary(entry)
            })
        }
        
        // 证书文件导入菜单
        if entry.url.pathExtension.lowercased() == "p12" {
            alert.addAction(UIAlertAction(title: .localized("Import Certificate Library"), style: .default) { _ in
                self._importCertificate(entry)
            })
        }
        
        if entry.url.pathExtension.lowercased() == "mobileprovision" {
            alert.addAction(UIAlertAction(title: .localized("Import Provisioning File"), style: .default) { _ in
                self._importProvision(entry)
            })
        }
        
        // 压缩包文件菜单
        if entry.isArchive {
            alert.addAction(UIAlertAction(title: "解压", style: .default) { _ in
                self._unarchive(entry)
            })
        }
        
        // 通用菜单
        alert.addAction(UIAlertAction(title: "重命名", style: .default) { _ in
            self._rename(entry)
        })
        
        alert.addAction(UIAlertAction(title: "分享", style: .default) { _ in
            self._share(entry)
        })
        
        alert.addAction(UIAlertAction(title: "删除", style: .destructive) { _ in
            self._delete(entry)
        })
        
        alert.addAction(UIAlertAction(title: "取消", style: .cancel))
        
        // iPad支持
        if let popover = alert.popoverPresentationController {
            popover.sourceView = UIApplication.topViewController()?.view
            popover.sourceRect = CGRect(x: UIScreen.main.bounds.midX, y: UIScreen.main.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        
        UIApplication.topViewController()?.present(alert, animated: true)
    }

    // MARK: - Multi-select helpers
    private func _toggleEdit() {
        isEditing.toggle()
        if !isEditing { selectedPaths.removeAll() }
    }
    private func _toggleSelect(_ entry: FileEntry) {
        if selectedPaths.contains(entry.path) { selectedPaths.remove(entry.path) }
        else { selectedPaths.insert(entry.path) }
    }
    @ViewBuilder private func _bottomBar() -> some View {
        if isEditing {
            ZStack {
                Color(UIColor.systemBackground).opacity(0.95).ignoresSafeArea(edges: .bottom)
                HStack {
                    Button("删除") { _bulkDeleteSelected() }
                        .foregroundColor(selectedPaths.isEmpty ? .gray : .red)
                        .disabled(selectedPaths.isEmpty)
                    Spacer()
                    Button("分享") { _shareSelected() }
                        .foregroundColor(selectedPaths.isEmpty ? .gray : .accentColor)
                        .disabled(selectedPaths.isEmpty)
                    Spacer()
                    Button("移动到…") { _moveSelected() }
                        .foregroundColor(selectedPaths.isEmpty ? .gray : .accentColor)
                        .disabled(selectedPaths.isEmpty)
                    Spacer()
                    Button("压缩") { _compressSelected() }
                        .foregroundColor(selectedPaths.isEmpty ? .gray : .orange)
                        .disabled(selectedPaths.isEmpty)
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
            }
            .frame(height: 56)
        }
    }
    private func _bulkDeleteSelected() {
        for p in selectedPaths { try? FileManager.default.removeItem(atPath: p) }
        selectedPaths.removeAll(); load()
    }
    private func _shareSelected() {
        let urls = items.filter { selectedPaths.contains($0.path) }.map { $0.url }
        guard !urls.isEmpty else { return }
        let vc = UIActivityViewController(activityItems: urls, applicationActivities: nil)
        UIApplication.topViewController()?.present(vc, animated: true)
    }
    private func _moveSelected() {
        // 简化：移动到当前目录新建文件夹
        let alert = UIAlertController(title: "移动到…", message: "将在当前目录创建并移动", preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "文件夹名称" }
        alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: .localized("OK"), style: .default) { _ in
            guard let name = alert.textFields?.first?.text, !name.isEmpty else { return }
            let destDir = url.appendingPathComponent(name)
            try? FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
            for p in selectedPaths {
                let src = URL(fileURLWithPath: p)
                let dest = destDir.appendingPathComponent(src.lastPathComponent)
                try? FileManager.default.moveItem(at: src, to: dest)
            }
            selectedPaths.removeAll(); load(); isEditing = false
        })
        UIApplication.topViewController()?.present(alert, animated: true)
    }
    
    private func _compressSelected() {
        let selectedFiles = items.filter { selectedPaths.contains($0.path) }
        selectedCompressFiles = selectedFiles
        showingCompressDialog = true
    }
}

// MARK: - Row
private struct FileRow: View {
    let entry: FileEntry
    var isEditing: Bool = false
    var checked: Bool = false
    
    var body: some View {
        HStack(spacing: 12) {
            if isEditing {
                Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(checked ? .accentColor : Color(UIColor.tertiaryLabel))
            }
            Image(systemName: entry.iconName)
                .foregroundColor(entry.iconColor)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(entry.name)
                    .font(.system(size: 16, weight: .semibold))
                    .lineLimit(1)
                if entry.isDirectory {
                    Text("\(entry.childrenCount) 项")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                } else {
                    Text("\(entry.sizeText)    \(entry.dateText)")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
            Button(action: { UIApplication.open(entry.url) }) {
                Image(systemName: "info.circle")
            }
            .buttonStyle(.plain)
        }
        .padding(.vertical, 6)
    }
}


private enum SortKey { case name, date, kind }

// MARK: - Import helpers
final class DocumentPickerProxy: NSObject, UIDocumentPickerDelegate {
    private let onPicked: ([URL]) -> Void
    init(onPicked: @escaping ([URL]) -> Void) { self.onPicked = onPicked }
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) { onPicked(urls) }
}

extension FilesBrowserView {
    private func _import() {
        let proxy = DocumentPickerProxy { urls in
            for src in urls {
                let fileName = src.lastPathComponent
                let dest = _getUniqueFileURL(parentDir: url, fileName: fileName)
                try? FileManager.default.copyItem(at: src, to: dest)
            }
            load()
        }
        activePickerProxy = proxy // keep strong reference
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.item], asCopy: true)
        picker.delegate = proxy
        UIApplication.topViewController()?.present(picker, animated: true)
    }
    private func _makeFolder() {
        let alert = UIAlertController(title: "新建文件夹", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "文件夹名称" }
        alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: .localized("OK"), style: .default) { _ in
            let name = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let n = name, !n.isEmpty else { return }
            let dest = url.appendingPathComponent(n)
            try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
            load()
        })
        UIApplication.topViewController()?.present(alert, animated: true)
    }
    private func _makeFile() {
        let alert = UIAlertController(title: "新建文件", message: nil, preferredStyle: .alert)
        alert.addTextField { $0.placeholder = "文件名.txt" }
        alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: .localized("OK"), style: .default) { _ in
            var name = alert.textFields?.first?.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "新建文件.txt"
            if name.isEmpty { name = "新建文件.txt" }
            let dest = url.appendingPathComponent(name)
            try? Data().write(to: dest)
            load()
        })
        UIApplication.topViewController()?.present(alert, animated: true)
    }
    
    // MARK: - Helper Functions
    private func _getUniqueDirectoryURL(parentDir: URL, baseName: String) -> URL {
        var counter = 1
        var finalName = baseName
        var finalURL = parentDir.appendingPathComponent(finalName)
        
        while FileManager.default.fileExists(atPath: finalURL.path) {
            finalName = "\(baseName)_\(counter)"
            finalURL = parentDir.appendingPathComponent(finalName)
            counter += 1
        }
        
        return finalURL
    }
    
    private func _getUniqueFileURL(parentDir: URL, fileName: String) -> URL {
        let fileExtension = (fileName as NSString).pathExtension
        let baseName = (fileName as NSString).deletingPathExtension
        
        var counter = 1
        var finalName = fileName
        var finalURL = parentDir.appendingPathComponent(finalName)
        
        while FileManager.default.fileExists(atPath: finalURL.path) {
            if fileExtension.isEmpty {
                finalName = "\(baseName)_\(counter)"
            } else {
                finalName = "\(baseName)_\(counter).\(fileExtension)"
            }
            finalURL = parentDir.appendingPathComponent(finalName)
            counter += 1
        }
        
        return finalURL
    }
    
    // MARK: - Certificate Import Functions
    private func _importCertificate(_ entry: FileEntry) {
        let alert = UIAlertController(title: .localized("Import Certificate"), message: .localized("Please enter certificate password"), preferredStyle: .alert)
        alert.addTextField { textField in
            textField.placeholder = .localized("Certificate Password")
            textField.isSecureTextEntry = true
        }
        
        alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: .localized("Import"), style: .default) { _ in
            let password = alert.textFields?.first?.text ?? ""
            self._performCertificateImport(p12URL: entry.url, password: password)
        })
        
        UIApplication.topViewController()?.present(alert, animated: true)
    }
    
    private func _importProvision(_ entry: FileEntry) {
        let alert = UIAlertController(title: .localized("Import Provisioning File"), message: .localized("Do you want to import this provisioning file?"), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel))
        alert.addAction(UIAlertAction(title: .localized("Import"), style: .default) { _ in
            self._performProvisionImport(provisionURL: entry.url)
        })
        
        UIApplication.topViewController()?.present(alert, animated: true)
    }
    
    private func _performCertificateImport(p12URL: URL, password: String) {
        // 显示导入进度
        let progressAlert = UIAlertController(title: .localized("Importing certificate..."), message: .localized("Please wait..."), preferredStyle: .alert)
        UIApplication.topViewController()?.present(progressAlert, animated: true)
        
        // 检查是否有对应的描述文件
        let provisionURL = _findMatchingProvisionFile(for: p12URL)
        
        if let provisionURL = provisionURL {
            // 有对应的描述文件，直接导入
            _importCertificatePair(p12URL: p12URL, provisionURL: provisionURL, password: password) { success, error in
                DispatchQueue.main.async {
                    progressAlert.dismiss(animated: true) {
                        if success {
                            let successAlert = UIAlertController(title: .localized("Import successful"), message: .localized("Certificate and provisioning file imported successfully"), preferredStyle: .alert)
                            successAlert.addAction(UIAlertAction(title: .localized("OK"), style: .default))
                            UIApplication.topViewController()?.present(successAlert, animated: true)
                        } else {
                            let errorAlert = UIAlertController(title: .localized("Import failed"), message: error ?? .localized("Unknown error"), preferredStyle: .alert)
                            errorAlert.addAction(UIAlertAction(title: .localized("OK"), style: .default))
                            UIApplication.topViewController()?.present(errorAlert, animated: true)
                        }
                    }
                }
            }
        } else {
            // 没有对应的描述文件，提示用户
            progressAlert.dismiss(animated: true) {
                let alert = UIAlertController(title: .localized("Missing Provisioning File"), message: .localized("No corresponding .mobileprovision file found. Please ensure certificate and provisioning files are in the same directory."), preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: .localized("OK"), style: .default))
                UIApplication.topViewController()?.present(alert, animated: true)
            }
        }
    }
    
    private func _performProvisionImport(provisionURL: URL) {
        // 显示导入进度
        let progressAlert = UIAlertController(title: .localized("Importing provisioning file..."), message: .localized("Please wait..."), preferredStyle: .alert)
        UIApplication.topViewController()?.present(progressAlert, animated: true)
        
        // 检查是否有对应的证书文件
        let p12URL = _findMatchingP12File(for: provisionURL)
        
        if let p12URL = p12URL {
            // 有对应的证书文件，提示用户输入密码
            progressAlert.dismiss(animated: true) {
                let alert = UIAlertController(title: .localized("Import Certificate Pair"), message: .localized("Found corresponding certificate file, please enter certificate password"), preferredStyle: .alert)
                alert.addTextField { textField in
                    textField.placeholder = .localized("Certificate Password")
                    textField.isSecureTextEntry = true
                }
                
                alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel))
                alert.addAction(UIAlertAction(title: .localized("Import"), style: .default) { _ in
                    let password = alert.textFields?.first?.text ?? ""
                    self._importCertificatePair(p12URL: p12URL, provisionURL: provisionURL, password: password) { success, error in
                        DispatchQueue.main.async {
                            if success {
                                let successAlert = UIAlertController(title: .localized("Import successful"), message: .localized("Certificate and provisioning file imported successfully"), preferredStyle: .alert)
                                successAlert.addAction(UIAlertAction(title: .localized("OK"), style: .default))
                                UIApplication.topViewController()?.present(successAlert, animated: true)
                            } else {
                                let errorAlert = UIAlertController(title: .localized("Import failed"), message: error ?? .localized("Unknown error"), preferredStyle: .alert)
                                errorAlert.addAction(UIAlertAction(title: .localized("OK"), style: .default))
                                UIApplication.topViewController()?.present(errorAlert, animated: true)
                            }
                        }
                    }
                })
                
                UIApplication.topViewController()?.present(alert, animated: true)
            }
        } else {
            // 没有对应的证书文件，提示用户
            progressAlert.dismiss(animated: true) {
                let alert = UIAlertController(title: .localized("Missing Certificate File"), message: .localized("No corresponding .p12 file found. Please ensure certificate and provisioning files are in the same directory."), preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: .localized("OK"), style: .default))
                UIApplication.topViewController()?.present(alert, animated: true)
            }
        }
    }
    
    private func _findMatchingProvisionFile(for p12URL: URL) -> URL? {
        let directory = p12URL.deletingLastPathComponent()
        let baseName = p12URL.deletingPathExtension().lastPathComponent
        
        // 尝试不同的命名模式
        let possibleNames = [
            "\(baseName).mobileprovision",
            "\(baseName)_描述文件.mobileprovision",
            "\(baseName)_provision.mobileprovision"
        ]
        
        for name in possibleNames {
            let provisionURL = directory.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: provisionURL.path) {
                return provisionURL
            }
        }
        
        // 如果没找到，查找目录下所有的.mobileprovision文件
        do {
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            let provisionFiles = files.filter { $0.pathExtension.lowercased() == "mobileprovision" }
            return provisionFiles.first
        } catch {
            return nil
        }
    }
    
    private func _findMatchingP12File(for provisionURL: URL) -> URL? {
        let directory = provisionURL.deletingLastPathComponent()
        let baseName = provisionURL.deletingPathExtension().lastPathComponent
        
        // 尝试不同的命名模式
        let possibleNames = [
            "\(baseName).p12",
            "\(baseName)_证书文件.p12",
            "\(baseName)_cert.p12"
        ]
        
        for name in possibleNames {
            let p12URL = directory.appendingPathComponent(name)
            if FileManager.default.fileExists(atPath: p12URL.path) {
                return p12URL
            }
        }
        
        // 如果没找到，查找目录下所有的.p12文件
        do {
            let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            let p12Files = files.filter { $0.pathExtension.lowercased() == "p12" }
            return p12Files.first
        } catch {
            return nil
        }
    }
    
    private func _importCertificatePair(p12URL: URL, provisionURL: URL, password: String, completion: @escaping (Bool, String?) -> Void) {
        // 验证密码
        guard FR.checkPasswordForCertificate(for: p12URL, with: password, using: provisionURL) else {
            completion(false, .localized("Certificate password is incorrect"))
            return
        }
        
        // 导入证书
        FR.handleCertificateFiles(
            p12URL: p12URL,
            provisionURL: provisionURL,
            p12Password: password,
            certificateName: ""
        ) { error in
            if let error = error {
                completion(false, error.localizedDescription)
            } else {
                completion(true, nil)
            }
        }
    }
}
