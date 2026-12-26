//
//  SourcesView.swift
//  Feather
//
//  Created by samara on 10.04.2025.
//

import CoreData
import AltSourceKit
import SwiftUI
import NimbleViews

// MARK: - View
struct SourcesView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @StateObject var viewModel = SourcesViewModel.shared
    @State private var _isAddingPresenting = false
    @State private var _addingSourceLoading = false
    @State private var _searchText = ""
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var blockState: BlockState
    
    private var _filteredSources: [AltSource] {
        _sources.filter { _searchText.isEmpty || ($0.name?.localizedCaseInsensitiveContains(_searchText) ?? false) }
    }
    
    @FetchRequest(
        entity: AltSource.entity(),
        sortDescriptors: [NSSortDescriptor(keyPath: \AltSource.name, ascending: true)],
        animation: .snappy
    ) private var _sources: FetchedResults<AltSource>
    
    // MARK: Body
    /// 作为文件页「软件源」分类嵌入时为 true（不再包裹导航容器，隐藏返回按钮）
    var embedded: Bool = false

    init(embedded: Bool = false) {
        self.embedded = embedded
    }

    var body: some View {
        Group {
            if embedded {
                _list
            } else {
                NBNavigationView("") { _list }
            }
        }
        .task(id: Array(_sources)) {
            await viewModel.fetchSources(_sources)
        }
    }

    @ViewBuilder
    private var _list: some View {
        NBListAdaptable {
            if !_filteredSources.isEmpty {
                NBSection(
                    .localized("Repositories"),
                    secondary: _filteredSources.count.description
                ) {
                    ForEach(_filteredSources) { source in
                        NavigationLink {
                            SourceAppsView(object: [source], viewModel: viewModel)
                        } label: {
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
        .safeAreaInset(edge: .top) {
            _topBar()
        }
        .safeAreaInset(edge: .bottom) {
            Color.clear
                .frame(height: 0)
        }
        .navigationBarBackButtonHidden(true)
        .refreshable {
            await viewModel.fetchSources(_sources, refresh: true)
        }
        .sheet(isPresented: $_isAddingPresenting) {
            SourcesAddView()
        }
    }

    @ViewBuilder
    private func _topBar() -> some View {
        ZStack {
            (embedded ? Color.clear : (colorScheme == .dark ? Color(.systemGray6) : Color(red: 0.25, green: 0.77, blue: 0.97)))
                .ignoresSafeArea(edges: embedded ? Edge.Set() : .top)
            HStack {
                if !embedded {
                    Button { dismiss() } label: {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 17, weight: .semibold))
                    }
                }
                Spacer()
                Text("软件源")
                    .font(.system(size: 17, weight: .semibold))
                Spacer()
                Button { _isAddingPresenting = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 17, weight: .semibold))
                }
                .disabled(_addingSourceLoading || blockState.isUdidBlocked)
            }
            .foregroundColor(embedded ? Color.primary : .white)
            .padding(.horizontal, 16)
        }
        .frame(height: embedded ? 44 : 56)
    }
}
