//
//  AppStoreDownloadView.swift
//  Feather
//

import SwiftUI
import UIKit
import NimbleViews
import AltSourceKit
import CoreData
import Foundation

struct AppStoreDownloadView: View {
    // MARK: - Segment Enum
    enum Segment { case sources, appstore }
    
    @State private var _segment: Segment = .appstore
    @State private var _query: String = ""
    @ObservedObject private var _downloadManager = DownloadManager.shared
    @ObservedObject private var _viewModel = SourcesViewModel.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var _allApps: [AppStoreAppItem] = []
    @State private var _isLoading = true
    @State private var _showUnlockSheet = false
    @State private var _selectedApp: AppStoreAppItem?
    @State private var _showToast = false
    @State private var _toastMessage = ""
    @State private var _toastType: ToastType = .success
    @State private var _showFilterSheet = false
    @State private var _selectedSourceFilter: String? = nil
    @State private var _showPaidOnly = false
    @State private var _keyboardHeight: CGFloat = 0
    @FocusState private var _isSearchFocused: Bool
    @State private var _refreshTrigger = UUID()
    
    // 解锁状态管理
    @State private var _unlockedApps: Set<String> = []
    
    // 软件源相关状态
    @State private var _isAddingPresenting = false
    @State private var _addingSourceLoading = false
    @State private var _selectedSourceForNavigation: AltSource?
    
    @FetchRequest(
        entity: AltSource.entity(),
        sortDescriptors: [NSSortDescriptor(keyPath: \AltSource.name, ascending: true)],
        animation: .snappy
    ) private var _sources: FetchedResults<AltSource>
    
    var body: some View {
        NBNavigationView("") {
            VStack(spacing: 12) {
                if _segment == .appstore {
                    _appstoreContent()
                } else {
                    _sourcesContent()
                }
            }
            .padding(.top, 8)
            .background(Color(.systemBackground))
            .onTapGesture {
                _isSearchFocused = false
            }
            .overlay(alignment: .top) {
                if _showToast {
                    ToastView(message: _toastMessage, type: _toastType, isPresented: $_showToast)
                        .zIndex(10001)
                }
            }
            .overlay {
                if _showUnlockSheet, let selectedApp = _selectedApp {
                    // 使用简化的解锁弹窗
                    AppStoreUnlockAlertView(
                        appName: selectedApp.name,
                        isPresented: $_showUnlockSheet,
                        onUnlock: { unlockCode in
                            _unlockWithCode(unlockCode, for: selectedApp)
                        },
                        onGetUnlockCode: {
                            _openPayURL(for: selectedApp)
                        }
                    )
                    .zIndex(10000)
                    .ignoresSafeArea(.all)
                }
            }
            .sheet(isPresented: $_showFilterSheet) {
                FilterSheetView(
                    selectedSource: $_selectedSourceFilter,
                    showPaidOnly: $_showPaidOnly,
                    availableSources: availableSources
                )
            }
            .sheet(isPresented: $_isAddingPresenting) {
                SourcesAddView()
            }
            .background(
                NavigationLink(
                    destination: _selectedSourceForNavigation != nil ? 
                        SourceAppsView(object: [_selectedSourceForNavigation!], viewModel: _viewModel) : 
                        nil,
                    isActive: Binding(
                        get: { _selectedSourceForNavigation != nil },
                        set: { if !$0 { _selectedSourceForNavigation = nil } }
                    )
                ) {
                    EmptyView()
                }
                .hidden()
            )
            .safeAreaInset(edge: .top) {
                _topBar()
            }
        }
        .onAppear {
            _loadApps(forceRefresh: false)
            _setupKeyboardObservers()
        }
        .onDisappear {
            _removeKeyboardObservers()
        }
        .onChange(of: _sources.count) { _ in
            _loadApps(forceRefresh: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: .cacheCleared)) { _ in
            _loadApps(forceRefresh: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: .allDataCleared)) { _ in
            _loadApps(forceRefresh: true)
        }
        .task(id: Array(_sources)) {
            await _viewModel.fetchSources(_sources)
        }
    }
    
    // MARK: - Top Bar
    @ViewBuilder
    private func _topBar() -> some View {
        ZStack {
            (colorScheme == .dark ? Color(.systemGray6) : Color(red: 0.25, green: 0.77, blue: 0.97))
                .ignoresSafeArea(edges: .top)
            
            // Centered segmented control
            Picker("seg", selection: $_segment) {
                Text("应用库").tag(Segment.appstore)
                Text("软件源").tag(Segment.sources)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 220)
            
            // Trailing action on the right
            HStack {
                Spacer()
                if _segment == .appstore {
                    Button(action: {
                        _showFilterSheet = true
                    }) {
                        Text("筛选")
                    }
                }
            }
            .padding(.horizontal, 16)
            .foregroundColor(.white)
            .font(.system(size: 15, weight: .semibold))
        }
        .frame(height: 56)
    }
    
    // MARK: - AppStore Content
    @ViewBuilder
    private func _appstoreContent() -> some View {
        VStack(spacing: 12) {
            _searchBar()
            
            if _isLoading {
                VStack {
                    ProgressView()
                    Text("加载应用中...")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(.top, 8)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if filteredApps.isEmpty {
                VStack {
                    Image(systemName: "app.badge")
                        .font(.system(size: 48))
                        .foregroundColor(.secondary)
                    Text("暂无应用")
                        .font(.headline)
                        .foregroundColor(.secondary)
                        .padding(.top, 8)
                    Text("请先添加软件源")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(filteredApps, id: \.id) { app in
                            AppStoreAppCardView(
                                app: app,
                                unlockedApps: _unlockedApps,
                                onShowUnlockSheet: {
                                    _selectedApp = app
                                    _showUnlockSheet = true
                                }
                            )
                        }
                    }
                    .padding(.vertical, 8)
                }
                .refreshable {
                    await _refreshAppDataAsync(forceRefresh: true)
                }
            }
        }
    }
    
    // MARK: - Sources Content
    @ViewBuilder
    private func _sourcesContent() -> some View {
        VStack(spacing: 12) {
            _searchBar()
            
            // 添加第三方软件源按钮
            Button(action: {
                _isAddingPresenting = true
            }) {
                HStack {
                    Image(systemName: "plus.circle.fill")
                        .foregroundColor(.accentColor)
                        .font(.system(size: 20))
                    Text("添加第三方软件源")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.primary)
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color(.systemGray6))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(Color(.systemGray4), lineWidth: 1)
                        )
                )
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 16)
            
            NBListAdaptable {
                if !_filteredSources.isEmpty {
                    NBSection(
                        .localized("Repositories"),
                        secondary: _filteredSources.count.description
                    ) {
                        ForEach(_filteredSources) { source in
                            Button(action: {
                                // 使用状态管理来处理导航
                                _selectedSourceForNavigation = source
                            }) {
                                SourcesCellView(source: source)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .overlay {
                if _filteredSources.isEmpty {
                    if #available(iOS 17, *) {
                        ContentUnavailableView {
                            Label(.localized("No Repositories"), systemImage: "globe.desk.fill")
                        } description: {
                            Text(.localized("Get started by adding your first repository."))
                        } actions: {
                            Button {
                                _isAddingPresenting = true
                            } label: {
                                NBButton(.localized("Add Source"), style: .text)
                            }
                        }
                    }
                }
            }
            .refreshable {
                await _viewModel.fetchSources(_sources, refresh: true)
            }
        }
    }
    
    // MARK: - Filtered Sources
    private var _filteredSources: [AltSource] {
        _sources.filter { _query.isEmpty || ($0.name?.localizedCaseInsensitiveContains(_query) ?? false) }
    }
    
    private func _loadApps(forceRefresh: Bool = false) {
        print("🔍 AppStore: 开始加载应用数据，强制刷新: \(forceRefresh)")
        print("🔍 AppStore: 软件源数量: \(_sources.count)")
        print("🔍 AppStore: SourcesViewModel 已有数据源数量: \(_viewModel.sources.count)")
        
        // 检查是否已有缓存数据且不需要强制刷新
        if !forceRefresh && !_allApps.isEmpty {
            print("🔍 AppStore: 使用现有缓存数据，应用数量: \(_allApps.count)")
            return
        }
        
        // 检查 SourcesViewModel 是否已有数据且不需要强制刷新
        if !forceRefresh && !_viewModel.sources.isEmpty {
            print("🔍 AppStore: SourcesViewModel 已有数据，直接使用")
            _processSourcesData()
            return
        }
        
        _isLoading = true
        
        Task {
            // 等待 SourcesViewModel 加载完成，支持强制刷新
            await _viewModel.fetchSources(_sources, refresh: forceRefresh)
            
            await MainActor.run {
                _processSourcesData()
            }
        }
    }
    
    private func _processSourcesData() {
        let loadedSources = _sources.compactMap { source in
            print("🔍 AppStore: 检查软件源: \(source.name ?? "未知")")
            return _viewModel.sources[source]
        }
        
        print("🔍 AppStore: 成功加载的软件源数量: \(loadedSources.count)")
        
        var allApps: [AppStoreAppItem] = []
        
        for source in loadedSources {
            print("🔍 AppStore: 处理软件源: \(source.name ?? "未知"), 应用数量: \(source.apps.count)")
            
            for app in source.apps {
                // 调试信息：查看应用描述数据
                print("🔍 AppStore: 应用: \(app.currentName)")
                print("🔍 AppStore: - versionDescription: \(app.versionDescription ?? "nil")")
                print("🔍 AppStore: - currentDescription: \(app.currentDescription ?? "nil")")
                print("🔍 AppStore: - subtitle: \(app.subtitle ?? "nil")")
                print("🔍 AppStore: - localizedDescription: \(app.localizedDescription ?? "nil")")
                
                let appItem = AppStoreAppItem(
                    id: app.id ?? UUID().uuidString,
                    name: app.currentName,
                    source: source.name ?? "未知源",
                    version: app.currentVersion ?? "1.0",
                    description: app.currentDescription ?? "一个很棒的应用",
                    size: app.size?.formattedByteCount ?? "未知大小",
                    date: app.currentDate?.date ?? Date(),
                    iconURL: app.iconURL,
                    downloadURL: app.currentDownloadUrl,
                    isPaid: app.lock == "1"
                )
                allApps.append(appItem)
                print("🔍 AppStore: 添加应用: \(app.currentName)")
            }
        }
        
        print("🔍 AppStore: 总共加载了 \(allApps.count) 个应用")
        
        _allApps = allApps
        _isLoading = false
        print("🔍 AppStore: 数据加载完成，应用数量: \(_allApps.count)")
    }
    
    private func _unlockWithCode(_ unlockCode: String, for app: AppStoreAppItem) {
        print("🔍 AppStore: 尝试解锁应用: \(app.name), 解锁码: \(unlockCode)")
        
        Task {
            await MainActor.run {
                _showToastMessage("正在验证解锁码...", type: .info)
            }
            
            // 调用实际的解锁 API
            let response = await _unlockWithCodeDirectly(unlockCode: unlockCode, app: app)
            
            // 无论成功还是失败都关闭弹窗
            _showUnlockSheet = false
            
            if response.isUnlocked {
                await MainActor.run {
                    _showToastMessage("解锁成功: \(response.message)", type: .success)
                    if let selectedApp = _selectedApp {
                        _unlockedApps.insert(selectedApp.id)
                        print("🔍 AppStore: 应用已解锁: \(selectedApp.name), ID: \(selectedApp.id)")
                    }
                }
                // 解锁成功后刷新应用数据，获取新的下载URL（不能在 MainActor.run 闭包内调用异步函数）
                await _refreshAppData()
            } else {
                await MainActor.run {
                    _showToastMessage("解锁失败: \(response.message)", type: .error)
                }
            }
        }
    }
    
    private func _refreshAppData() async {
        print("🔍 AppStore: 解锁成功后刷新应用数据")
        
        // 显示加载状态
        await MainActor.run {
            _isLoading = true
        }
        
        // 等待 SourcesViewModel 重新加载完成
        await _viewModel.fetchSources(_sources, refresh: true)
        
        let loadedSources = _sources.compactMap { source in
            print("🔍 AppStore: 刷新检查软件源: \(source.name ?? "未知")")
            return _viewModel.sources[source]
        }
        
        print("🔍 AppStore: 刷新成功加载的软件源数量: \(loadedSources.count)")
        
        var allApps: [AppStoreAppItem] = []
        
        for source in loadedSources {
            print("🔍 AppStore: 刷新处理软件源: \(source.name ?? "未知"), 应用数量: \(source.apps.count)")
            
            for app in source.apps {
                let appItem = AppStoreAppItem(
                    id: app.id ?? UUID().uuidString,
                    name: app.currentName,
                    source: source.name ?? "未知源",
                    version: app.currentVersion ?? "1.0",
                    description: app.currentDescription ?? "一个很棒的应用",
                    size: app.size?.formattedByteCount ?? "未知大小",
                    date: app.currentDate?.date ?? Date(),
                    iconURL: app.iconURL,
                    downloadURL: app.currentDownloadUrl,
                    isPaid: app.lock == "1"
                )
                allApps.append(appItem)
            }
        }
        
        print("🔍 AppStore: 刷新总共加载了 \(allApps.count) 个应用")
        
        await MainActor.run {
            _allApps = allApps
            _isLoading = false
            print("🔍 AppStore: 刷新数据加载完成，应用数量: \(_allApps.count)")
        }
    }
    
    private func _refreshAppDataAsync(forceRefresh: Bool = false) async {
        print("🔍 AppStore: 下拉刷新应用数据，强制刷新: \(forceRefresh)")
        
        // 显示加载状态
        await MainActor.run {
            _isLoading = true
        }
        
        // 等待 SourcesViewModel 加载完成，支持强制刷新
        await _viewModel.fetchSources(_sources, refresh: forceRefresh)
        
        let loadedSources = _sources.compactMap { source in
            print("🔍 AppStore: 刷新检查软件源: \(source.name ?? "未知")")
            return _viewModel.sources[source]
        }
        
        print("🔍 AppStore: 刷新成功加载的软件源数量: \(loadedSources.count)")
        
        var allApps: [AppStoreAppItem] = []
        
        for source in loadedSources {
            print("🔍 AppStore: 刷新处理软件源: \(source.name ?? "未知"), 应用数量: \(source.apps.count)")
            
            for app in source.apps {
                let appItem = AppStoreAppItem(
                    id: app.id ?? UUID().uuidString,
                    name: app.currentName,
                    source: source.name ?? "未知源",
                    version: app.currentVersion ?? "1.0",
                    description: app.currentDescription ?? "一个很棒的应用",
                    size: app.size?.formattedByteCount ?? "未知大小",
                    date: app.currentDate?.date ?? Date(),
                    iconURL: app.iconURL,
                    downloadURL: app.currentDownloadUrl,
                    isPaid: app.lock == "1"
                )
                allApps.append(appItem)
            }
        }
        
        print("🔍 AppStore: 刷新总共加载了 \(allApps.count) 个应用")
        
        await MainActor.run {
            _allApps = allApps
            _isLoading = false
            print("🔍 AppStore: 刷新数据加载完成，应用数量: \(_allApps.count)")
        }
    }
    
    private func _openPayURL(for app: AppStoreAppItem) {
        print("🔍 AppStore: 打开购买页面: \(app.name)")
        
        // 1) 找到对应的源与仓库信息
        guard let altSource = _sources.first(where: { $0.name == app.source }) else {
            _showToastMessage("未找到对应软件源", type: .error)
            return
        }
        
        let repo = _viewModel.sources[altSource]
        
        // 2) 计算候选购买链接（优先 payURL，其次 unlockURL，再次 website，最后回退为源URL）
        let candidates: [String?] = [
            repo?.payURL?.absoluteString,
            repo?.unlockURL?.absoluteString,
            repo?.website?.absoluteString,
            altSource.sourceURL?.absoluteString
        ]
        
        guard var link = candidates.compactMap({ $0 }).first, !link.isEmpty else {
            _showToastMessage("未配置购买链接，请在源页面查看", type: .info)
            return
        }
        
        // 3) 追加 udid（若需要）
        if !link.lowercased().contains("udid=") {
            if let udid = _getDeviceUDID(), !udid.isEmpty, var comps = URLComponents(string: link) {
                var items = comps.queryItems ?? []
                items.append(URLQueryItem(name: "udid", value: udid))
                comps.queryItems = items
                link = comps.url?.absoluteString ?? link
            }
        }
        
        // 4) 尝试打开外部浏览器
        if let url = URL(string: link) {
            // 关闭弹窗后再跳转，避免遮挡
            _showUnlockSheet = false
            DispatchQueue.main.async {
                UIApplication.shared.open(url, options: [:], completionHandler: nil)
            }
        } else {
            _showToastMessage("购买链接无效", type: .error)
        }
    }
    
    private func _showToastMessage(_ message: String, type: ToastType) {
        _toastMessage = message
        _toastType = type
        _showToast = true
        
        // 3秒后自动隐藏
        Task {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            await MainActor.run {
                _showToast = false
            }
        }
    }
    
    private var filteredApps: [AppStoreAppItem] {
        var apps = _allApps
        
        // 搜索过滤
        if !_query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            apps = apps.filter { 
                $0.name.localizedCaseInsensitiveContains(_query) || 
                $0.source.localizedCaseInsensitiveContains(_query) ||
                $0.description.localizedCaseInsensitiveContains(_query)
            }
        }
        
        // 软件源过滤
        if let sourceFilter = _selectedSourceFilter {
            apps = apps.filter { $0.source == sourceFilter }
        }
        
        // 付费应用过滤
        if _showPaidOnly {
            apps = apps.filter { $0.isPaid }
        }
        
        // 按时间降序排序（最新的在前）
        return apps.sorted { $0.date > $1.date }
    }
    
    private var availableSources: [String] {
        Array(Set(_allApps.map { $0.source })).sorted()
    }
    
    private func _setupKeyboardObservers() {
        NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillShowNotification,
            object: nil,
            queue: .main
        ) { notification in
            if let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                withAnimation(.easeInOut(duration: 0.3)) {
                    _keyboardHeight = keyboardFrame.height
                }
            }
        }
        
        NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillHideNotification,
            object: nil,
            queue: .main
        ) { _ in
            withAnimation(.easeInOut(duration: 0.3)) {
                _keyboardHeight = 0
            }
        }
    }
    
    private func _removeKeyboardObservers() {
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillHideNotification, object: nil)
    }
    
    @ViewBuilder
    private func _searchBar() -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.secondary)
            TextField(
                _segment == .appstore ? .localized("搜索应用") : .localized("搜索软件源"), 
                text: $_query
            )
                .textFieldStyle(.plain)
                .focused($_isSearchFocused)
                .onSubmit {
                    _isSearchFocused = false
                }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(UIColor.systemGray6)))
    }
    
    private func _unlockWithCodeDirectly(unlockCode: String, app: AppStoreAppItem) async -> UnlockResponse {
        print("🔍 AppStore: 直接调用解锁API，应用: \(app.name), 解锁码: \(unlockCode)")
        
        // 获取设备UDID
        guard let udid = _getDeviceUDID() else {
            return UnlockResponse(status: .noUDID, message: "未获取设备udid")
        }
        
        // 通过软件源名称找到对应的AltSource对象
        guard let altSource = _sources.first(where: { $0.name == app.source }) else {
            return UnlockResponse(status: .networkError, message: "未找到软件源: \(app.source)")
        }
        
        // 获取软件源的URL
        guard let sourceURL = altSource.sourceURL?.absoluteString else {
            return UnlockResponse(status: .networkError, message: "软件源URL无效: \(app.source)")
        }
        
        // 构建解锁URL
        let unlockURLString = "\(sourceURL)?udid=\(udid)&code=\(unlockCode)"
        
        guard let url = URL(string: unlockURLString) else {
            return UnlockResponse(status: .networkError, message: "无效的解锁接口URL")
        }
        
        print("🔍 AppStore: 解锁接口URL: \(unlockURLString)")
        
        do {
            let (data, response) = try await URLSession.shared.data(from: url)
            
            guard let httpResponse = response as? HTTPURLResponse,
                  httpResponse.statusCode == 200 else {
                return UnlockResponse(status: .networkError, message: "网络请求失败")
            }
            
            // 解析响应
            if let jsonObject = try JSONSerialization.jsonObject(with: data, options: []) as? [String: Any] {
                print("🔍 AppStore: 收到解锁响应: \(jsonObject)")
                
                // 检查解锁码接口的标准响应格式 {"code":0,"msg":"..."}
                if let code = jsonObject["code"] as? Int,
                   let message = jsonObject["msg"] as? String {
                    
                    print("🔍 AppStore: 解锁码响应 - code: \(code), msg: \(message)")
                    
                    // 根据code和msg判断解锁状态
                    // 首先检查消息内容，因为有些软件源可能返回code=0但消息是错误信息
                    if message.contains("解锁码不存在") || message.contains("解锁码无效") {
                        return UnlockResponse(status: .notFound, message: "解锁码无效")
                    } else if message.contains("解锁码已过期") {
                        return UnlockResponse(status: .expired, message: "解锁码已过期")
                    } else if message.contains("未获取设备udid") {
                        return UnlockResponse(status: .noUDID, message: message)
                    } else if code == 0 {
                        // code=0 且没有错误消息，检查是否包含成功关键词
                        if message.contains("ok") || message.contains("解锁成功") || message.contains("success") {
                            return UnlockResponse(status: .unlocked, message: "应用解锁成功")
                        } else {
                            // code=0 但消息不是成功，可能是其他状态
                            return UnlockResponse(status: .unknown, message: message)
                        }
                    } else {
                        // code != 0 表示失败
                        return UnlockResponse(status: .unknown, message: message)
                    }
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
    
    private func _getDeviceUDID() -> String? {
        let udid = UDIDManager.shared.getDeviceUDID()
        return udid.isEmpty ? nil : udid
    }
}

// MARK: - Models & Views
struct AppStoreAppItem: Identifiable {
    let id: String
    let name: String
    let source: String
    let version: String
    let description: String
    let size: String
    let date: Date
    let iconURL: URL?
    let downloadURL: URL?
    let isPaid: Bool
    
    // 转换为ASRepository.App
    func toASRepositoryApp() -> ASRepository.App {
        let appData: [String: Any] = [
            "id": id,
            "name": name,
            "version": version,
            "size": Int64(size.replacingOccurrences(of: "MB", with: "").replacingOccurrences(of: "GB", with: "").trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0,
            "downloadURL": downloadURL?.absoluteString ?? "",
            "iconURL": iconURL?.absoluteString ?? "",
            "description": description,
            "screenshotURLs": [],
            "developer": "",
            "category": ""
        ]
        
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: appData)
            let decoder = JSONDecoder()
            return try decoder.decode(ASRepository.App.self, from: jsonData)
        } catch {
            print("🔍 AppStoreAppItem: App解码失败: \(error)")
            // 如果解码失败，返回一个基本的App实例
            return _createBasicApp()
        }
    }
    
    private func _createBasicApp() -> ASRepository.App {
        // 使用最简单的方式创建App
        let minimalData: [String: Any] = [
            "id": id,
            "name": name,
            "apps": []
        ]
        
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: minimalData)
            let decoder = JSONDecoder()
            return try decoder.decode(ASRepository.App.self, from: jsonData)
        } catch {
            print("🔍 AppStoreAppItem: 基本App创建失败: \(error)")
            // 最后的备用方案：使用最简单的JSON数据
            return _createMinimalApp()
        }
    }
    
    // 转换为ASRepository
    func toASRepository() -> ASRepository {
        // 创建一个最小的有效Repository数据
        let repositoryData: [String: Any] = [
            "name": source,
            "id": source,
            "sourceURL": source,
            "description": "",
            "apps": [],
            "news": [],
            "unlockURL": source,
            "website": NSNull(),
            "iconURL": NSNull(),
            "headerURL": NSNull(),
            "tintColor": NSNull(),
            "message": NSNull(),
            "sourceicon": NSNull(),
            "payURL": NSNull(),
            "patreonURL": NSNull(),
            "userInfo": NSNull(),
            "featuredApps": NSNull()
        ]
        
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: repositoryData)
            let decoder = JSONDecoder()
            return try decoder.decode(ASRepository.self, from: jsonData)
        } catch {
            print("🔍 AppStoreAppItem: Repository解码失败: \(error)")
            // 如果解码失败，创建一个最基本的Repository实例
            return _createBasicRepository()
        }
    }
    
    private func _createBasicRepository() -> ASRepository {
        // 使用最简单的方式创建Repository
        let minimalData: [String: Any] = [
            "name": source,
            "id": source,
            "apps": []
        ]
        
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: minimalData)
            let decoder = JSONDecoder()
            return try decoder.decode(ASRepository.self, from: jsonData)
        } catch {
            print("🔍 AppStoreAppItem: 基本Repository创建失败: \(error)")
            // 最后的备用方案：使用最简单的JSON数据
            return _createMinimalRepository()
        }
    }
    
    private func _createMinimalApp() -> ASRepository.App {
        // 使用最简单的JSON数据创建App
        let minimalData: [String: Any] = [
            "id": id,
            "name": name
        ]
        
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: minimalData)
            let decoder = JSONDecoder()
            return try decoder.decode(ASRepository.App.self, from: jsonData)
        } catch {
            print("🔍 AppStoreAppItem: 最小App创建也失败: \(error)")
            // 如果连最简单的都失败，我们使用一个空的JSON
            let emptyData = "{}".data(using: .utf8)!
            let decoder = JSONDecoder()
            do {
                return try decoder.decode(ASRepository.App.self, from: emptyData)
            } catch {
                // 如果连空JSON都失败，我们抛出一个运行时错误
                fatalError("无法创建ASRepository.App实例: \(error)")
            }
        }
    }
    
    private func _createMinimalRepository() -> ASRepository {
        // 使用最简单的JSON数据创建Repository
        let minimalData: [String: Any] = [
            "name": source,
            "id": source
        ]
        
        do {
            let jsonData = try JSONSerialization.data(withJSONObject: minimalData)
            let decoder = JSONDecoder()
            return try decoder.decode(ASRepository.self, from: jsonData)
        } catch {
            print("🔍 AppStoreAppItem: 最小Repository创建也失败: \(error)")
            // 如果连最简单的都失败，我们使用一个空的JSON
            let emptyData = "{}".data(using: .utf8)!
            let decoder = JSONDecoder()
            do {
                return try decoder.decode(ASRepository.self, from: emptyData)
            } catch {
                // 如果连空JSON都失败，我们抛出一个运行时错误
                fatalError("无法创建ASRepository实例: \(error)")
            }
        }
    }
}

struct AppStoreAppCardView: View {
    let app: AppStoreAppItem
    let unlockedApps: Set<String>
    let onShowUnlockSheet: (() -> Void)?
    @ObservedObject private var downloadManager = DownloadManager.shared
    
    // 获取当前应用的下载状态
    private var downloadStatus: Download? {
        // 通过URL匹配下载任务，URL应该是唯一的
        guard let downloadURL = app.downloadURL else { return nil }
        
        let matchingDownload = downloadManager.downloads.first { download in
            download.url.absoluteString == downloadURL.absoluteString
        }
        
        // 调试信息
        if let download = matchingDownload {
            print("🔍 AppStore: 找到下载任务 - 应用: \(app.name), 状态: \(download.state), URL: \(download.url.absoluteString)")
        } else {
            print("🔍 AppStore: 未找到下载任务 - 应用: \(app.name), URL: \(downloadURL.absoluteString)")
            print("🔍 AppStore: 当前下载任务数量: \(downloadManager.downloads.count)")
            for (index, download) in downloadManager.downloads.enumerated() {
                print("🔍 AppStore: 下载任务[\(index)] - ID: \(download.id), URL: \(download.url.absoluteString), 状态: \(download.state)")
            }
        }
        
        return matchingDownload
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                // 应用图标
                if let iconURL = app.iconURL {
                    AsyncImage(url: iconURL) { image in
                        image
                            .resizable()
                            .aspectRatio(contentMode: .fit)
                    } placeholder: {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(UIColor.systemGray5))
                            .overlay {
                                Image(systemName: "app.fill")
                                    .foregroundColor(.accentColor)
                            }
                    }
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(UIColor.systemGray5))
                            .frame(width: 64, height: 64)
                        Image(systemName: "app.fill")
                            .foregroundColor(.accentColor)
                    }
                }
                
                VStack(alignment: .leading, spacing: 6) {
                    Text(app.name)
                        .font(.system(size: 15, weight: .semibold))
                        .lineLimit(1)
                        .foregroundColor(.primary)
                    
                    HStack(spacing: 8) {
                        Text("应用")
                            .foregroundColor(.secondary)
                        Text("- \(app.source)")
                            .foregroundColor(.secondary)
                    }
                    .font(.caption)
                    
                    Text("V\(app.version) | \(app.size) | \(DateFormatter.localizedString(from: app.date, dateStyle: .short, timeStyle: .none))")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                
                // 下载按钮
                if app.isPaid && app.downloadURL == nil && !unlockedApps.contains(app.id) {
                    // 需要解锁的付费应用
                    if _shouldShowGetUDIDButton() {
                        Button(action: {
                            UDIDAcquisitionService.shared.start()
                        }) {
                            Text("获取UDID")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .frame(width: 80, height: 32)
                        .background(Color.red)
                        .cornerRadius(8)
                    } else {
                        Button(action: {
                            onShowUnlockSheet?()
                        }) {
                            Text("解锁")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(.white)
                        }
                        .frame(width: 80, height: 32)
                        .background(Color.orange)
                        .cornerRadius(8)
                    }
                } else if let downloadURL = app.downloadURL {
                    _downloadButton(downloadURL: downloadURL)
                } else if app.isPaid && unlockedApps.contains(app.id) {
                    // 已解锁但还没有下载URL，显示等待状态
                    Button(action: {}) {
                        Text("等待中")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                    }
                    .frame(width: 80, height: 32)
                    .background(Color(.systemGray3))
                    .cornerRadius(8)
                    .disabled(true)
                } else {
                    Button(action: {}) {
                        Text("已下载")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.secondary)
                    }
                    .frame(width: 80, height: 32)
                    .background(Color(.systemGray5))
                    .cornerRadius(8)
                    .disabled(true)
                }
            }
            
            // 应用描述
            if !app.description.isEmpty {
                Divider()
                    .padding(.vertical, 8)
                
                Text(app.description)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(.systemBackground))
                .shadow(color: .black.opacity(0.05), radius: 8, x: 0, y: 2)
        )
        .padding(.vertical, 6)
    }
    
    // MARK: - Helper Methods
    private func _shouldShowGetUDIDButton() -> Bool {
        // 检查是否没有UDID
        let udid = UDIDManager.shared.getDeviceUDID()
        return udid.isEmpty
    }
    
    @ViewBuilder
    private func _downloadButton(downloadURL: URL) -> some View {
        if let download = downloadStatus {
            // 有下载任务，根据状态显示不同按钮
            switch download.state {
            case .waiting:
                Button(action: {
                    downloadManager.resumeDownload(download)
                }) {
                    Text("等待中")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                }
                .frame(width: 80, height: 32)
                .background(Color(.systemGray3))
                .cornerRadius(8)
                
            case .downloading:
                Button(action: {
                    downloadManager.cancelDownload(download)
                }) {
                    VStack(spacing: 2) {
                        Text("下载中")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(.white)
                        Text("\(Int(download.progress * 100))%")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundColor(.white.opacity(0.8))
                    }
                }
                .frame(width: 80, height: 32)
                .background(Color.blue)
                .cornerRadius(8)
                
            case .completed:
                Button(action: {}) {
                    Text("已完成")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                }
                .frame(width: 80, height: 32)
                .background(Color.green)
                .cornerRadius(8)
                .disabled(true)
                
            case .failed:
                Button(action: {
                    downloadManager.resumeDownload(download)
                }) {
                    Text("重试")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.white)
                }
                .frame(width: 80, height: 32)
                .background(Color.red)
                .cornerRadius(8)
            }
        } else {
            // 没有下载任务，显示下载按钮
            Button(action: { 
                let downloadId = "FeatherManualDownload_AppStore_\(app.id)_\(UUID().uuidString)"
                _ = downloadManager.startDownload(from: downloadURL, id: downloadId)
            }) {
                Text("下载")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.white)
            }
            .frame(width: 80, height: 32)
            .background(Color.blue)
            .cornerRadius(8)
        }
    }
}


// MARK: - Filter Sheet
struct FilterSheetView: View {
    @Binding var selectedSource: String?
    @Binding var showPaidOnly: Bool
    let availableSources: [String]
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack(spacing: 20) {
                // 软件源筛选
                VStack(alignment: .leading, spacing: 12) {
                    Text("软件源")
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            // 全部选项
                            Button(action: {
                                selectedSource = nil
                            }) {
                                Text("全部")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundColor(selectedSource == nil ? .white : .primary)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 20)
                                            .fill(selectedSource == nil ? Color.accentColor : Color(.systemGray5))
                                    )
                            }
                            
                            // 各个软件源
                            ForEach(availableSources, id: \.self) { source in
                                Button(action: {
                                    selectedSource = source
                                }) {
                                    Text(source)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(selectedSource == source ? .white : .primary)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 8)
                                        .background(
                                            RoundedRectangle(cornerRadius: 20)
                                                .fill(selectedSource == source ? Color.accentColor : Color(.systemGray5))
                                        )
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }
                }
                
                // 付费应用筛选
                VStack(alignment: .leading, spacing: 12) {
                    Text("应用类型")
                        .font(.headline)
                        .foregroundColor(.primary)
                    
                    Toggle("仅显示付费应用", isOn: $showPaidOnly)
                        .font(.system(size: 16, weight: .medium))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 12)
                                .fill(Color(.systemGray6))
                        )
                }
                
                Spacer()
            }
            .padding(.top, 20)
            .navigationTitle("筛选")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("重置") {
                        selectedSource = nil
                        showPaidOnly = false
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}

// MARK: - AppStore Unlock Alert View
struct AppStoreUnlockAlertView: View {
    let appName: String
    @Binding var isPresented: Bool
    @State private var unlockCode = ""
    @State private var isUnlocking = false
    @State private var keyboardHeight: CGFloat = 0
    
    let onUnlock: (String) -> Void
    let onGetUnlockCode: () -> Void
    
    var body: some View {
        ZStack {
            // 背景遮罩 - 设置最高层级
            Color.black.opacity(0.3)
                .ignoresSafeArea(.all)
                .zIndex(9999)
                .onTapGesture {
                    isPresented = false
                }
            
            // 弹窗内容 - 居中，最高层级，响应键盘
            VStack(spacing: 16) {
                // 标题和取消按钮
                HStack {
                    Spacer()
                    Button(action: {
                        isPresented = false
                    }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                            .frame(width: 24, height: 24)
                    }
                }
                
                // 标题
                Text("解锁软件源")
                    .font(.title3)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                
                // 说明文字
                Text("软件源解锁与秒签无任何关系，请自己确认源的有效性，请勿添加非法应用源。")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                
                // 解锁码输入区域
                VStack(alignment: .leading, spacing: 6) {
                    Text("解锁码")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                    
                    TextField("请输入解锁码", text: $unlockCode)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                        .font(.subheadline)
                }
                .padding(.horizontal, 12)
                
                // 按钮组
                VStack(spacing: 8) {
                    if _shouldShowGetUDIDButton() {
                        // 没有UDID时显示获取UDID按钮
                        Button(action: {
                            UDIDAcquisitionService.shared.start()
                        }) {
                            HStack {
                                Image(systemName: "iphone")
                                    .foregroundColor(.red)
                                Text("获取设备UDID")
                                    .fontWeight(.medium)
                                    .foregroundColor(.red)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(Color(.systemGray6))
                            .cornerRadius(6)
                        }
                    } else {
                        // 有UDID时显示解锁相关按钮
                        // 解锁按钮
                        Button(action: {
                            if !unlockCode.isEmpty {
                                isUnlocking = true
                                onUnlock(unlockCode)
                            }
                        }) {
                            HStack {
                                Image(systemName: "lock.fill")
                                    .foregroundColor(.primary)
                                Text(isUnlocking ? "解锁中..." : "解锁")
                                    .fontWeight(.medium)
                                    .foregroundColor(.primary)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(Color(.systemGray6))
                            .cornerRadius(6)
                        }
                        .disabled(unlockCode.isEmpty || isUnlocking)
                        
                        // 购买解锁码按钮
                        Button(action: {
                            onGetUnlockCode()
                        }) {
                            HStack {
                                Image(systemName: "cart.fill")
                                    .foregroundColor(.blue)
                                Text("购买解锁码")
                                    .fontWeight(.medium)
                                    .foregroundColor(.blue)
                            }
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(Color(.systemGray6))
                            .cornerRadius(6)
                        }
                    }
                }
                .padding(.horizontal, 12) // 调整内边距
            }
            .padding(.vertical, 20) // 调整内边距
            .padding(.horizontal, 16) // 调整内边距
            .background(Color(.systemBackground))
            .cornerRadius(12) // 调整圆角半径
            .shadow(radius: 15) // 调整阴影半径
            .padding(.horizontal, 40) // 调整外边距
            .zIndex(10000) // 确保弹窗内容在背景遮罩之上
            .offset(y: -keyboardHeight / 2) // 根据键盘高度向上移动
        }
        .zIndex(10002) // 确保整个弹窗组件在最高层级
        .onAppear {
            print("🔍 AppStoreUnlockAlertView: 弹窗已显示")
            unlockCode = ""
            isUnlocking = false
            _setupKeyboardObservers()
        }
        .onDisappear {
            isUnlocking = false
            _removeKeyboardObservers()
        }
    }
    
    private func _shouldShowGetUDIDButton() -> Bool {
        // 检查是否没有UDID
        let udid = UDIDManager.shared.getDeviceUDID()
        return udid.isEmpty
    }
    
    
    private func _setupKeyboardObservers() {
        NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillShowNotification,
            object: nil,
            queue: .main
        ) { notification in
            if let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                keyboardHeight = keyboardFrame.height
            }
        }
        
        NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillHideNotification,
            object: nil,
            queue: .main
        ) { _ in
            keyboardHeight = 0
        }
    }
    
    private func _removeKeyboardObservers() {
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillHideNotification, object: nil)
    }
}


