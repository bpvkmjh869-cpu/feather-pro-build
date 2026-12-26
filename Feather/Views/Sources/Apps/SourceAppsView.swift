//
//  SourceAppsView.swift
//  Feather
//
//  Created by samara on 1.05.2025.
//

import SwiftUI
import AltSourceKit
import NimbleViews
import UIKit


// MARK: - Extension: View (Enil)
extension SourceAppsView {
    enum SortOption: String, CaseIterable {
        case `default` = "default"
        case name
        case date
        
        var displayName: String {
            switch self {
            case .default:  .localized("Default")
            case .name:     .localized("Name")
            case .date:     .localized("Date")
            }
        }
    }
}

// MARK: - View
struct SourceAppsView: View {
    @AppStorage("Feather.sortOptionRawValue") private var _sortOptionRawValue: String = SortOption.default.rawValue
    @AppStorage("Feather.sortAscending") private var _sortAscending: Bool = true
    
    @State private var _sortOption: SortOption = .default
    @State private var _selectedRoute: SourceAppRoute?
    
    @State var isLoading = true
    @State var hasLoadedOnce = false
    @State private var _searchText = ""

    private var _navigationTitle: String {
        if object.count == 1 {
            object[0].name ?? .localized("Unknown")
        } else {
            .localized("%lld Sources", arguments: object.count)
        }
    }
    
    var object: [AltSource]
    @ObservedObject var viewModel: SourcesViewModel
    @State private var _sources: [ASRepository]?
    
    // 弹窗状态管理
    @State private var _showUnlockSheet = false
    @State private var _selectedApp: ASRepository.App?
    @State private var _selectedSource: ASRepository?
    
    // 顶部提示状态
    @State private var _showToast = false
    @State private var _toastMessage = ""
    @State private var _toastType: ToastType = .success
    
    // MARK: Body
    var body: some View {
        ZStack {
            if
                let _sources,
                !_sources.isEmpty
            {
                SourceAppsTableRepresentableView(
                    sources: _sources,
                    searchText: $_searchText,
                    sortOption: $_sortOption,
                    sortAscending: $_sortAscending,
                    onSelect: {self._selectedRoute = $0},
                    onShowUnlockSheet: { app, source in
                        _selectedApp = app
                        _selectedSource = source
                        _showUnlockSheet = true
                    },
                    onRefresh: {
                        _refreshSources()
                    }
                )
                .ignoresSafeArea()
            } else {
                ProgressView()
            }
        }
        .navigationTitle(_navigationTitle)
        .searchable(text: $_searchText, placement: .platform())
        .toolbarTitleMenu {
            if
                let _sources,
                _sources.count == 1
            {
                if let url = _sources[0].website {
                    Button(.localized("Visit Website"), systemImage: "globe") {
                        UIApplication.open(url)
                    }
                }
                
                if let url = _sources[0].patreonURL {
                    Button(.localized("Visit Patreon"), systemImage: "dollarsign.circle") {
                        UIApplication.open(url)
                    }
                }
            }
            
            Divider()
            
            Button(.localized("Copy"), systemImage: "doc.on.doc") {
                UIPasteboard.general.string = object.map {
                    $0.sourceURL!.absoluteString
                }.joined(separator: "\n")
                UINotificationFeedbackGenerator().notificationOccurred(.success)
            }
        }
        .toolbar {
            NBToolbarMenu(
                systemImage: "line.3.horizontal.decrease",
                style: .icon,
                placement: .topBarTrailing
            ) {
                _sortActions()
            }
        }
        .onAppear {
            if !hasLoadedOnce, viewModel.isFinished {
                _load()
                hasLoadedOnce = true
            }
            _sortOption = SortOption(rawValue: _sortOptionRawValue) ?? .default
        }
        .onChange(of: viewModel.isFinished) { _ in
            _load()
        }
        .onChange(of: _sortOption) { newValue in
            _sortOptionRawValue = newValue.rawValue
        }
        .navigationDestinationIfAvailable(item: $_selectedRoute) { route in
            SourceAppsDetailView(source: route.source, app: route.app)
        }
        .overlay {
            // 解锁弹窗 - 覆盖整个屏幕
            if _showUnlockSheet,
               let app = _selectedApp,
               let source = _selectedSource {
                UnlockAlertView(
                    app: app,
                    source: source,
                    isPresented: $_showUnlockSheet,
                    onUnlock: { code in
                        _unlockWithCode(code)
                    },
                    onGetUnlockCode: {
                        _openPayURL()
                    }
                )
                .zIndex(10000) // 设置最高层级
                .ignoresSafeArea(.all) // 覆盖整个屏幕
            }
        }
        .overlay(alignment: .top) {
            // 顶部提示
            if _showToast {
                ToastView(
                    message: _toastMessage,
                    type: _toastType,
                    isPresented: $_showToast
                )
                .zIndex(10001) // 确保在弹窗之上
                .transition(.move(edge: .top).combined(with: .opacity))
                .animation(.easeInOut(duration: 0.3), value: _showToast)
            }
        }
    }
    
    // MARK: - Refresh Methods
    private func _refreshSources() {
        print("🔍 SourceAppsView: 下拉刷新软件源数据")
        // 重新加载软件源数据，强制刷新缓存
        Task {
            await viewModel.fetchSources(object, refresh: true)
            await MainActor.run {
                _sources = viewModel.sources.values.map { $0 }
            }
        }
    }
    
    // MARK: - Unlock Methods
    private func _unlockWithCode(_ code: String) {
        guard let app = _selectedApp, let source = _selectedSource else { return }
        
        Task {
            let response = await UnlockManager.shared.unlockWithCode(app: app, source: source, code: code)
            
            await MainActor.run {
                _showUnlockSheet = false
                _selectedApp = nil
                _selectedSource = nil
                
                // 显示顶部提示
                _showToastMessage(response: response)
            }
        }
    }
    
    private func _showToastMessage(response: UnlockResponse) {
        // 构建提示消息
        let message: String
        let type: ToastType
        
        if response.isUnlocked {
            message = "解锁成功: \(response.message)"
            type = .success
        } else {
            message = "解锁失败: \(response.message)"
            type = .error
        }
        
        // 显示顶部提示
        _toastMessage = message
        _toastType = type
        _showToast = true
        
        // 3秒后自动隐藏
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            _showToast = false
        }
        
        print("🔍 SourceAppsView: 解锁响应 - \(message)")
    }
    
    private func _openPayURL() {
        guard let source = _selectedSource, let payURL = source.payURL else {
            print("🔍 SourceAppsView: 无法获取支付URL")
            return
        }
        
        UIApplication.shared.open(payURL)
    }
    
    private func _load() {
        isLoading = true
        
        Task {
            let loadedSources = object.compactMap { viewModel.sources[$0] }
            _sources = loadedSources
            withAnimation(.easeIn(duration: 0.2)) {
                isLoading = false
            }
        }
    }
    
    struct SourceAppRoute: Identifiable, Hashable {
        let source: ASRepository
        let app: ASRepository.App
        let id: String = UUID().uuidString
    }
}

// MARK: - Extension: View (Sort)
extension SourceAppsView {
    @ViewBuilder
    private func _sortActions() -> some View {
        Section(.localized("Filter by")) {
            ForEach(SortOption.allCases, id: \.displayName) { opt in
                _sortButton(for: opt)
            }
        }
    }
    
    private func _sortButton(for option: SortOption) -> some View {
        Button {
            if _sortOption == option {
                _sortAscending.toggle()
            } else {
                _sortOption = option
                _sortAscending = true
            }
        } label: {
            HStack {
                Text(option.displayName)
                Spacer()
                if _sortOption == option {
                    Image(systemName: _sortAscending ? "chevron.up" : "chevron.down")
                }
            }
        }
    }
}

import SwiftUI

extension View {
    @ViewBuilder
    func navigationDestinationIfAvailable<Item: Identifiable & Hashable, Destination: View>(
        item: Binding<Item?>,
        @ViewBuilder destination: @escaping (Item) -> Destination
    ) -> some View {
        if #available(iOS 17, *) {
            self.navigationDestination(item: item, destination: destination)
        } else {
            self
        }
    }
}

// MARK: - Toast View
