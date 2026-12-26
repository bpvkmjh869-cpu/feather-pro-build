//
//  ContentView.swift
//  Feather
//
//  Created by samara on 10.04.2025.
//

import SwiftUI
import CoreData
import NimbleViews

// MARK: - View
struct LibraryView: View {
	enum Segment { case unsigned, signed }
	@StateObject var downloadManager = DownloadManager.shared
	@Environment(\.colorScheme) private var colorScheme
	
	@State private var _selectedInfoAppPresenting: AnyApp?
	@State private var _selectedSigningAppPresenting: AnyApp?
	@State private var _selectedInstallAppPresenting: AnyApp?
	@State private var _isAnySheetPresenting = false
	@State private var _isClosingSheet = false
	@State private var _isImportingPresenting = false
	@State private var _isDownloadingPresenting = false
	@State private var _alertDownloadString: String = "" // for _isDownloadingPresenting
	
	// MARK: Selection State
	@State private var _selectedAppUUIDs: Set<String> = []
	@State private var _editMode: EditMode = .inactive
	
	// MARK: Refresh State
	@State private var _refreshTrigger = UUID()
	
	@State private var _searchText = ""
	@State private var _segment: Segment = .unsigned

	
	@Namespace private var _namespace
	
	// horror
	private func filteredAndSortedApps<T>(from apps: FetchedResults<T>) -> [T] where T: NSManagedObject {
		apps.filter {
			_searchText.isEmpty ||
			(($0.value(forKey: "name") as? String)?.localizedCaseInsensitiveContains(_searchText) ?? false)
		}
	}
	
	private var _filteredSignedApps: [Signed] {
		filteredAndSortedApps(from: _signedApps)
	}
	
	private var _filteredImportedApps: [Imported] {
		filteredAndSortedApps(from: _importedApps)
	}
	
	// MARK: Fetch
	@FetchRequest(
		entity: Signed.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \Signed.date, ascending: false)],
		animation: .snappy
	) private var _signedApps: FetchedResults<Signed>
	
	@FetchRequest(
		entity: Imported.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \Imported.date, ascending: false)],
		animation: .snappy
	) private var _importedApps: FetchedResults<Imported>
	
	// MARK: Body
    /// 作为文件页「应用库」分类嵌入时为 true（不再包裹导航容器）
    var embedded: Bool = false

    init(embedded: Bool = false) {
        self.embedded = embedded
    }

    var body: some View {
        Group {
            if embedded {
                _content
            } else {
                NBNavigationView("") { _content }
            }
        }
    }

    @ViewBuilder
    private var _content: some View {
        _mainContent
            .modifier(ContentModifiers(
                selectedInfoAppPresenting: $_selectedInfoAppPresenting,
                selectedInstallAppPresenting: $_selectedInstallAppPresenting,
                selectedSigningAppPresenting: $_selectedSigningAppPresenting,
                isAnySheetPresenting: $_isAnySheetPresenting,
                isClosingSheet: $_isClosingSheet,
                isImportingPresenting: $_isImportingPresenting,
                isDownloadingPresenting: $_isDownloadingPresenting,
                alertDownloadString: $_alertDownloadString,
                downloadManager: downloadManager,
                signedApps: _signedApps,
                editMode: $_editMode,
                selectedAppUUIDs: $_selectedAppUUIDs,
                namespace: _namespace
            ))
            .id(_refreshTrigger) // 添加刷新触发器
            .onReceive(NotificationCenter.default.publisher(for: .importedAppsCleared)) { _ in
                _refreshTrigger = UUID()
            }
            .onReceive(NotificationCenter.default.publisher(for: .signedAppsCleared)) { _ in
                _refreshTrigger = UUID()
            }
            .onReceive(NotificationCenter.default.publisher(for: .allDataCleared)) { _ in
                _refreshTrigger = UUID()
            }
    }
    
    @ViewBuilder
    private var _mainContent: some View {
        VStack(spacing: 10) {
            _searchBar()
            _appList()
        }
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { _dismissKeyboard() })
        .scrollDismissesKeyboard(.interactively)
        .overlay { _emptyStateOverlay() }
        .safeAreaInset(edge: .top) { _topBar() }
        .safeAreaInset(edge: .bottom) { _bottomBar() }
        .environment(\.editMode, $_editMode)
        .toolbar(_editMode.isEditing ? .hidden : .visible, for: .tabBar)
    }
    
    @ViewBuilder
    private func _appList() -> some View {
        NBListAdaptable {
            if !_filteredSignedApps.isEmpty || !_filteredImportedApps.isEmpty {
                if _segment == .signed {
                    ForEach(_filteredSignedApps, id: \.uuid) { app in
                        _appCell(for: app)
                    }
                } else {
                    ForEach(_filteredImportedApps, id: \.uuid) { app in
                        _appCell(for: app)
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func _appCell(for app: AppInfoPresentable) -> some View {
        LibraryCellView(
            app: app,
            selectedInfoAppPresenting: $_selectedInfoAppPresenting,
            selectedSigningAppPresenting: $_selectedSigningAppPresenting,
            selectedInstallAppPresenting: $_selectedInstallAppPresenting,
            selectedAppUUIDs: $_selectedAppUUIDs
        )
        .compatMatchedTransitionSource(id: app.uuid ?? "", ns: _namespace)
    }
    
    @ViewBuilder
    private func _emptyStateOverlay() -> some View {
        if _segment == .signed && _filteredSignedApps.isEmpty {
            if #available(iOS 17, *) {
                ContentUnavailableView {
                    Label(.localized("No Signed Apps"), systemImage: "checkmark.circle")
                } description: {
                    Text(.localized("No signed applications found. Sign some apps to see them here."))
                } actions: {
                    Menu { _importActions() } label: { NBButton(.localized("Import"), style: .text) }
                }
            }
        } else if _segment == .unsigned && _filteredImportedApps.isEmpty {
            if #available(iOS 17, *) {
                ContentUnavailableView {
                    Label(.localized("No Apps"), systemImage: "questionmark.app.fill")
                } description: {
                    Text(.localized("Get started by importing your first IPA file."))
                } actions: {
                    Menu { _importActions() } label: { NBButton(.localized("Import"), style: .text) }
                }
            }
        }
    }
    
    @ViewBuilder
    private func _topBar() -> some View {
        ZStack {
            (embedded ? Color.clear : (colorScheme == .dark ? Color(.systemGray6) : Color(red: 0.25, green: 0.77, blue: 0.97)))
                .ignoresSafeArea(edges: embedded ? Edge.Set() : .top)
            // Centered segmented control
            Picker("seg", selection: $_segment) {
                Text("未签名").tag(Segment.unsigned)
                Text("已签名").tag(Segment.signed)
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 220)

            // Leading select all (only in edit mode)
            HStack {
                if _editMode.isEditing {
                    Button("全选") { _toggleSelectAll() }
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .foregroundColor(embedded ? Color.primary : .white)

            // Trailing action on the right
            HStack {
                Spacer()
                Button(_editMode.isEditing ? "完成" : "选择") { _editMode = _editMode.isEditing ? .inactive : .active }
            }
            .padding(.horizontal, 16)
            .foregroundColor(embedded ? Color.primary : .white)
        }
        .frame(height: embedded ? 44 : 56)
    }
    
    @ViewBuilder
    private func _bottomBar() -> some View {
        if _editMode.isEditing {
            ZStack {
                Color(UIColor.systemBackground)
                    .opacity(0.95)
                    .ignoresSafeArea(edges: .bottom)
                HStack {
                    Button("删除") { _bulkDeleteSelectedApps() }
                        .foregroundColor(_selectedAppUUIDs.isEmpty ? .gray : .red)
                        .disabled(_selectedAppUUIDs.isEmpty)
                    Spacer()
                    Button("签名") { _openSigningForSelection() }
                        .foregroundColor(_selectedAppUUIDs.isEmpty ? .gray : .accentColor)
                        .disabled(_selectedAppUUIDs.isEmpty)
                    Spacer()
                    Button("完成") { _editMode = .inactive }
                        .foregroundColor(.accentColor)
                }
                .padding(.horizontal, 28)
                .padding(.vertical, 10)
            }
            .frame(height: 56)
        }
    }

// MARK: - Content Modifiers
struct ContentModifiers: ViewModifier {
    @Binding var selectedInfoAppPresenting: AnyApp?
    @Binding var selectedInstallAppPresenting: AnyApp?
    @Binding var selectedSigningAppPresenting: AnyApp?
    @Binding var isAnySheetPresenting: Bool
    @Binding var isClosingSheet: Bool
    @Binding var isImportingPresenting: Bool
    @Binding var isDownloadingPresenting: Bool
    @Binding var alertDownloadString: String
    @ObservedObject var downloadManager: DownloadManager
    let signedApps: FetchedResults<Signed>
    @Binding var editMode: EditMode
    @Binding var selectedAppUUIDs: Set<String>
    let namespace: Namespace.ID
    
    func body(content: Content) -> some View {
        content
            .modifier(SheetModifiers(
                selectedInfoAppPresenting: $selectedInfoAppPresenting,
                selectedInstallAppPresenting: $selectedInstallAppPresenting,
                selectedSigningAppPresenting: $selectedSigningAppPresenting,
                isAnySheetPresenting: $isAnySheetPresenting,
                isImportingPresenting: $isImportingPresenting,
                isDownloadingPresenting: $isDownloadingPresenting,
                alertDownloadString: $alertDownloadString,
                downloadManager: downloadManager,
                namespace: namespace
            ))
            .modifier(NotificationModifiers(
                signedApps: signedApps,
                selectedInstallAppPresenting: $selectedInstallAppPresenting,
                isAnySheetPresenting: $isAnySheetPresenting,
                selectedAppUUIDs: $selectedAppUUIDs,
                editMode: $editMode
            ))
    }
}

// MARK: - Sheet Modifiers
struct SheetModifiers: ViewModifier {
    @Binding var selectedInfoAppPresenting: AnyApp?
    @Binding var selectedInstallAppPresenting: AnyApp?
    @Binding var selectedSigningAppPresenting: AnyApp?
    @Binding var isAnySheetPresenting: Bool
    @Binding var isImportingPresenting: Bool
    @Binding var isDownloadingPresenting: Bool
    @Binding var alertDownloadString: String
    let downloadManager: DownloadManager
    let namespace: Namespace.ID
    
    func body(content: Content) -> some View {
        content
            .sheet(item: $selectedInfoAppPresenting, onDismiss: {
                isAnySheetPresenting = false
            }) { app in
                LibraryInfoView(app: app.base)
            }
            .sheet(item: $selectedInstallAppPresenting) { app in
                InstallPreviewView(app: app.base, isSharing: app.archive)
                    .presentationDetents([.height(200)])
                    .presentationDragIndicator(.visible)
                    .compatPresentationRadius(21)
            }
            .fullScreenCover(item: $selectedSigningAppPresenting, onDismiss: {
                isAnySheetPresenting = false
            }) { app in
                SigningView(app: app.base)
                    .compatNavigationTransition(id: app.base.uuid ?? "", ns: namespace)
            }
            .sheet(isPresented: $isImportingPresenting) {
                FileImporterRepresentableView(
                    allowedContentTypes:  [.ipa, .tipa],
                    allowsMultipleSelection: true,
                    onDocumentsPicked: { urls in
                        guard !urls.isEmpty else { return }
                        for url in urls {
                            let id = "FeatherManualDownload_\(UUID().uuidString)"
                            let dl = downloadManager.startArchive(from: url, id: id)
                            try? downloadManager.handlePachageFile(url: url, dl: dl)
                        }
                    }
                )
                .ignoresSafeArea()
            }
            .alert(.localized("Import from URL"), isPresented: $isDownloadingPresenting) {
                TextField(.localized("URL"), text: $alertDownloadString)
                    .textInputAutocapitalization(.never)
                Button(.localized("Cancel"), role: .cancel) { alertDownloadString = "" }
                Button(.localized("OK")) {
                    if let url = URL(string: alertDownloadString) {
                        _ = downloadManager.startDownload(from: url, id: "FeatherManualDownload_\(UUID().uuidString)")
                    }
                }
            }
    }
}

// MARK: - Notification Modifiers
struct NotificationModifiers: ViewModifier {
    let signedApps: FetchedResults<Signed>
    @Binding var selectedInstallAppPresenting: AnyApp?
    @Binding var isAnySheetPresenting: Bool
    @Binding var selectedAppUUIDs: Set<String>
    @Binding var editMode: EditMode
    
    func body(content: Content) -> some View {
        content
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("Feather.installApp"))) { _ in
                if let latest = signedApps.first { 
                    selectedInstallAppPresenting = AnyApp(base: latest)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for: Notification.Name("Feather.clearInstallState"))) { _ in
                // 清除安装状态，防止自动弹出安装弹窗
                selectedInstallAppPresenting = nil
                isAnySheetPresenting = false
            }
            .onChange(of: editMode) { mode in
                if mode == .inactive { selectedAppUUIDs.removeAll() }
            }
    }
}

	// MARK: Helpers (UI)
	@ViewBuilder
	private func _searchBar() -> some View {
		HStack(spacing: 8) {
			Image(systemName: "magnifyingglass").foregroundColor(.secondary)
			TextField(.localized("搜索"), text: $_searchText).textFieldStyle(.plain)
		}
		.padding(.horizontal, 12)
		.padding(.vertical, 10)
		.background(
			RoundedRectangle(cornerRadius: 10, style: .continuous)
				.fill(Color(UIColor.systemGray6))
		)
	}

	@ViewBuilder
	private func _importActions() -> some View {
		Button(.localized("Import from Files"), systemImage: "folder") {
			_isImportingPresenting = true
		}
		Button(.localized("Import from URL"), systemImage: "globe") {
			_isDownloadingPresenting = true
		}
	}

	// MARK: Helpers (Data)
	private func _bulkDeleteSelectedApps() {
		let selectedApps = _getAllApps().filter { app in
			guard let uuid = app.uuid else { return false }
			return _selectedAppUUIDs.contains(uuid)
		}
		for app in selectedApps { Storage.shared.deleteApp(for: app) }
		_selectedAppUUIDs.removeAll()
	}

	private func _getAllApps() -> [AppInfoPresentable] {
		switch _segment {
		case .signed: return _filteredSignedApps
		case .unsigned: return _filteredImportedApps
		}
	}

    private func _dismissKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }

    private func _toggleSelectAll() {
        let all = _getAllApps()
        let allIds = Set(all.compactMap { $0.uuid })
        if allIds.subtracting(_selectedAppUUIDs).isEmpty {
            // already all selected -> deselect
            _selectedAppUUIDs.removeAll()
        } else {
            _selectedAppUUIDs = allIds
        }
    }

    private func _openSigningForSelection() {
        guard let firstId = _selectedAppUUIDs.first else { return }
        let all = _getAllApps()
        if let app = all.first(where: { $0.uuid == firstId }) {
            _selectedSigningAppPresenting = AnyApp(base: app)
        }
    }
}
