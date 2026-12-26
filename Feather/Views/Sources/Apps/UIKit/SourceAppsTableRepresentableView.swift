//
//  SourceAppsTableView.swift
//  Feather
//
//  Created by samara on 3.05.2025.
//

import SwiftUI
import AltSourceKit

// MARK: - Representable
struct SourceAppsTableRepresentableView: UIViewRepresentable {
	var sources: [ASRepository]
	@Binding var searchText: String
	@Binding var sortOption: SourceAppsView.SortOption
	@Binding var sortAscending: Bool
	var onSelect: (SourceAppsView.SourceAppRoute) -> Void
	var onShowUnlockSheet: ((ASRepository.App, ASRepository) -> Void)?
	var onRefresh: (() -> Void)?
	
	func makeUIView(context: Context) -> UITableView {
		print("🔍 SourceAppsTableRepresentableView: makeUIView 被调用")
		
		let tableView = UITableView(frame: .zero, style: .plain)
		tableView.delegate = context.coordinator
		tableView.dataSource = context.coordinator
		tableView.register(UITableViewCell.self, forCellReuseIdentifier: "AppCell")
		tableView.register(UITableViewHeaderFooterView.self, forHeaderFooterViewReuseIdentifier: "SectionHeader")
		
		// 添加下拉刷新控件
		let refreshControl = UIRefreshControl()
		refreshControl.addTarget(context.coordinator, action: #selector(Coordinator.refreshData), for: .valueChanged)
		tableView.refreshControl = refreshControl
		
		// iOS 16兼容性：始终允许选择，但在didSelectRowAt中处理
		tableView.allowsSelection = true
		
		// iOS 16性能优化
		tableView.estimatedRowHeight = 80
		tableView.rowHeight = UITableView.automaticDimension
		tableView.sectionHeaderHeight = UITableView.automaticDimension
		tableView.estimatedSectionHeaderHeight = 30
		
		print("🔍 SourceAppsTableRepresentableView: 表格视图创建完成，源数量: \(sources.count)")
		
		// 设置header
		if let firstSource = sources.first, sources.count == 1 {
			var headerView: AnyView?
			
			// 优先显示公告栏
			if let message = firstSource.message, !message.isEmpty {
				headerView = AnyView(AnnouncementBanner(message: message))
			}
			// 如果没有公告栏，显示新闻
			else if let news = firstSource.news, !news.isEmpty {
				headerView = AnyView(SourceNewsView(news: news))
			}
			
			if let headerView = headerView {
				let header = UIHostingController(rootView: headerView)
				header.view.translatesAutoresizingMaskIntoConstraints = true
				header.view.backgroundColor = .clear
				
				// 计算header高度
				let fixedHeight: CGFloat = headerView is AnnouncementBanner ? 100 : 161
				let width = tableView.bounds.width
				header.view.frame = CGRect(origin: .zero, size: CGSize(width: width, height: fixedHeight))

				DispatchQueue.main.async {
					tableView.tableHeaderView = header.view
				}
			}
		}
		
		tableView.alpha = 0
		
		UIView.transition(with: tableView,  duration: 0.5, options: [.transitionCrossDissolve], animations: {
			tableView.alpha = 1
		}, completion: nil)
		
		return tableView
	}
	
	func updateUIView(_ tableView: UITableView, context: Context) {
		context.coordinator.uiTableView = tableView
		
		let sourcesChanged = context.coordinator.sources != sources
		let searchChanged = context.coordinator.searchText != searchText
		let sortOptionChanged = context.coordinator.sortOption != sortOption
		let sortDirectionChanged = context.coordinator.sortAscending != sortAscending
		
		context.coordinator.sources = sources
		context.coordinator.searchText = searchText
		context.coordinator.sortOption = sortOption
		context.coordinator.sortAscending = sortAscending
		
		if sourcesChanged || searchChanged || sortOptionChanged || sortDirectionChanged {
			context.coordinator.invalidateCache()
		}
	}
	
	func makeCoordinator() -> Coordinator {
		Coordinator(
			sources: sources,
			searchText: searchText,
			sortOption: sortOption,
			sortAscending: sortAscending,
			onSelect: onSelect,
			onShowUnlockSheet: onShowUnlockSheet,
			onRefresh: onRefresh
		)
	}
}

// MARK: - Representable Extension: Coordinator
extension SourceAppsTableRepresentableView { class Coordinator: NSObject, UITableViewDataSource, UITableViewDelegate {
	var sources: [ASRepository]
	var searchText: String
	var sortOption: SourceAppsView.SortOption
	var sortAscending: Bool
	let onSelect: (SourceAppsView.SourceAppRoute) -> Void
	let onShowUnlockSheet: ((ASRepository.App, ASRepository) -> Void)?
	let onRefresh: (() -> Void)?
	
	private var _groupedAppsByNameFirstLetter: [String: [(source: ASRepository, app: ASRepository.App)]] = [:]
	private var _groupedAppsByDate: [String: [(source: ASRepository, app: ASRepository.App)]] = [:]
	private var _sortedSectionTitles: [String] = []
	
	private var _cachedSortedApps: [(source: ASRepository, app: ASRepository.App)] = []
	weak var uiTableView: UITableView?
	private var _isProcessingSelection = false
	
	private var _allAppsWithSource: [(source: ASRepository, app: ASRepository.App)] {
		sources.flatMap { source in source.apps.map { (source: source, app: $0) } }
	}
	
	private var _sortedApps: [(source: ASRepository, app: ASRepository.App)] {
		if !_cachedSortedApps.isEmpty {
			return _cachedSortedApps
		}
		_cachedSortedApps = _calculateSortedApps()
		return _cachedSortedApps
	}
	
	init(
		sources: [ASRepository],
		searchText: String,
		sortOption: SourceAppsView.SortOption,
		sortAscending: Bool,
		onSelect: @escaping (SourceAppsView.SourceAppRoute) -> Void,
		onShowUnlockSheet: ((ASRepository.App, ASRepository) -> Void)? = nil,
		onRefresh: (() -> Void)? = nil
	) {
		self.sources = sources
		self.searchText = searchText
		self.sortOption = sortOption
		self.sortAscending = sortAscending
		self.onSelect = onSelect
		self.onShowUnlockSheet = onShowUnlockSheet
		self.onRefresh = onRefresh
		super.init()
		
		if sortOption != .default {
			invalidateCache()
		}
	}
	
	private func _calculateSortedApps() -> [(source: ASRepository, app: ASRepository.App)] {
		print("🔍 SourceAppsTableRepresentableView: _calculateSortedApps 开始")
		print("🔍 SourceAppsTableRepresentableView: 总应用数量: \(_allAppsWithSource.count)")
		print("🔍 SourceAppsTableRepresentableView: 搜索文本: '\(searchText)'")
		print("🔍 SourceAppsTableRepresentableView: 排序选项: \(sortOption)")
		print("🔍 SourceAppsTableRepresentableView: 升序: \(sortAscending)")
		
		// 处理所有应用，不限制数量
		let appsToProcess = _allAppsWithSource
		print("🔍 SourceAppsTableRepresentableView: 处理应用数量: \(appsToProcess.count)")
		
		let filtered = appsToProcess.filter {
			searchText.isEmpty ||
			($0.app.name?.localizedCaseInsensitiveContains(searchText) ?? false) ||
			($0.app.description?.localizedCaseInsensitiveContains(searchText) ?? false) ||
			($0.app.subtitle?.localizedCaseInsensitiveContains(searchText) ?? false) ||
			($0.app.currentDescription?.localizedCaseInsensitiveContains(searchText) ?? false)
		}
		print("🔍 SourceAppsTableRepresentableView: 过滤后应用数量: \(filtered.count)")
		
		switch sortOption {
		case .default:
			_groupedAppsByDate = [:]
			_groupedAppsByNameFirstLetter = [:]
			_sortedSectionTitles = []
			return sortAscending ? filtered : filtered.reversed()
		case .date:
			let sorted = filtered.sorted {
				let d1 = $0.app.currentDate?.date ?? .distantPast
				let d2 = $1.app.currentDate?.date ?? .distantPast
				return sortAscending ? (d1 < d2) : (d1 > d2)
			}
			
			let formatter = DateFormatter()
			formatter.dateFormat = "MMMM d, yyyy"
			
			let grouped = Dictionary(grouping: sorted) {
				$0.app.currentDate?.date.stripTime() ?? .distantPast
			}
			
			let sortedDates = grouped.keys.sorted(by: { sortAscending ? $0 > $1 : $0 < $1 })
			
			_groupedAppsByDate = grouped.reduce(into: [:]) { result, pair in
				let key = formatter.string(from: pair.key)
				result[key] = pair.value
			}
			
			_sortedSectionTitles = sortedDates.map { formatter.string(from: $0) }
			return sorted
		case .name:
			let sorted = filtered.sorted {
				let n1 = $0.app.name ?? ""
				let n2 = $1.app.name ?? ""
				let comparison = n1.localizedCaseInsensitiveCompare(n2) == .orderedAscending
				return sortAscending ? comparison : !comparison
			}
			_groupedAppsByNameFirstLetter = Dictionary(grouping: sorted) {
				let first = $0.app.name?.trimmingCharacters(in: .whitespacesAndNewlines).first?.uppercased() ?? "#"
				return first.range(of: "[A-Z]", options: .regularExpression) != nil ? first : "#"
			}
			_sortedSectionTitles = _groupedAppsByNameFirstLetter.keys.sorted(by: {
				if $0 == "#" { return false }
				if $1 == "#" { return true }
				return sortAscending ? $0 < $1 : $0 > $1
			})
			return sorted
		}
	}
	
	func invalidateCache() {
		// 统一缓存更新处理，兼容iOS 16和17+
		print("🔍 SourceAppsTableRepresentableView: 开始更新缓存")
		
		// iOS 16兼容：直接在主线程计算，避免死锁
		if #available(iOS 17, *) {
			// iOS 17+: 使用后台线程计算，提高性能
			DispatchQueue.global(qos: .userInitiated).async {
				let newSortedApps = self._calculateSortedApps()
				
				DispatchQueue.main.async {
					self._cachedSortedApps = newSortedApps
					if let tableView = self.uiTableView {
						UIView.transition(with: tableView, duration: 0.3, options: [.transitionCrossDissolve], animations: {
							tableView.reloadData()
						})
					}
				}
			}
		} else {
			// iOS 16: 直接在主线程计算，避免死锁
			print("🔍 SourceAppsTableRepresentableView: iOS16直接计算缓存")
			let newSortedApps = self._calculateSortedApps()
			self._cachedSortedApps = newSortedApps
			if let tableView = self.uiTableView {
				tableView.reloadData()
			}
		}
	}
	
	// MARK: TableView
	
	func numberOfSections(in tableView: UITableView) -> Int {
		switch sortOption {
		case .default: 1
		case .name, .date: _sortedSectionTitles.count
		}
	}
	
	func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
		switch sortOption {
		case .default: _sortedApps.count
		case .name: _groupedAppsByNameFirstLetter[_sortedSectionTitles[section]]?.count ?? 0
		case .date: _groupedAppsByDate[_sortedSectionTitles[section]]?.count ?? 0
		}
	}
	
	func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
		print("🔍 SourceAppsTableRepresentableView: cellForRowAt \(indexPath.section)-\(indexPath.row)")
		
		let cell = tableView.dequeueReusableCell(withIdentifier: "AppCell", for: indexPath)
		let entry: (source: ASRepository, app: ASRepository.App)
		switch sortOption {
		case .default: 
			entry = _sortedApps[indexPath.row]
			print("🔍 SourceAppsTableRepresentableView: 使用default排序，应用: \(entry.app.currentName ?? "未知")")
		case .name: 
			entry = _groupedAppsByNameFirstLetter[_sortedSectionTitles[indexPath.section]]?[indexPath.row] ?? _sortedApps[indexPath.row]
			print("🔍 SourceAppsTableRepresentableView: 使用name排序，应用: \(entry.app.currentName ?? "未知")")
		case .date: 
			entry = _groupedAppsByDate[_sortedSectionTitles[indexPath.section]]?[indexPath.row] ?? _sortedApps[indexPath.row]
			print("🔍 SourceAppsTableRepresentableView: 使用date排序，应用: \(entry.app.currentName ?? "未知")")
		}

		if #available(iOS 16, *) {
			print("🔍 SourceAppsTableRepresentableView: 使用UIHostingConfiguration (iOS 16+)")
			cell.contentConfiguration = UIHostingConfiguration {
				SourceAppsCellView(
					source: entry.source, 
					app: entry.app,
					onShowUnlockSheet: { app, source in
						print("🔍 SourceAppsTableRepresentableView: 解锁弹窗回调被触发")
						self.onShowUnlockSheet?(app, source)
					}
				)
			}
		} else {
			print("🔍 SourceAppsTableRepresentableView: 使用UIHostingController (iOS 15及以下)")
			// iOS 15及以下使用传统方式
			let hostingController = UIHostingController(rootView: SourceAppsCellView(
				source: entry.source, 
				app: entry.app,
				onShowUnlockSheet: { app, source in
					print("🔍 SourceAppsTableRepresentableView: 解锁弹窗回调被触发 (传统方式)")
					self.onShowUnlockSheet?(app, source)
				}
			))
			hostingController.view.backgroundColor = .clear
			hostingController.view.translatesAutoresizingMaskIntoConstraints = false
			
			// 移除旧的子视图
			cell.contentView.subviews.forEach { $0.removeFromSuperview() }
			cell.contentView.addSubview(hostingController.view)
			
			NSLayoutConstraint.activate([
				hostingController.view.topAnchor.constraint(equalTo: cell.contentView.topAnchor),
				hostingController.view.leadingAnchor.constraint(equalTo: cell.contentView.leadingAnchor),
				hostingController.view.trailingAnchor.constraint(equalTo: cell.contentView.trailingAnchor),
				hostingController.view.bottomAnchor.constraint(equalTo: cell.contentView.bottomAnchor)
			])
		}
		
		print("🔍 SourceAppsTableRepresentableView: cell配置完成")
		return cell
	}
	
	func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
		print("🔍 SourceAppsTableRepresentableView: 点击行 \(indexPath.section)-\(indexPath.row)")
		
		// iOS 16兼容性：即使allowsSelection=false，didSelectRowAt仍可能被调用
		// 添加额外的保护检查
		guard tableView.allowsSelection else { 
			print("🔍 SourceAppsTableRepresentableView: 选择被禁用，跳过")
			return 
		}
		
		// 防止重复点击
		guard !_isProcessingSelection else {
			print("🔍 SourceAppsTableRepresentableView: 正在处理选择，跳过")
			return
		}
		_isProcessingSelection = true
		
		tableView.deselectRow(at: indexPath, animated: true)
		
		// 统一的选择处理，兼容iOS 16和17+
		let entry: (source: ASRepository, app: ASRepository.App)
		switch self.sortOption {
		case .default: entry = self._sortedApps[indexPath.row]
		case .name: entry = self._groupedAppsByNameFirstLetter[self._sortedSectionTitles[indexPath.section]]?[indexPath.row] ?? self._sortedApps[indexPath.row]
		case .date: entry = self._groupedAppsByDate[self._sortedSectionTitles[indexPath.section]]?[indexPath.row] ?? self._sortedApps[indexPath.row]
		}
		
		print("🔍 SourceAppsTableRepresentableView: 选择应用 \(entry.app.currentName ?? "未知")")
		self.onSelect(SourceAppsView.SourceAppRoute(source: entry.source, app: entry.app))
		
		// iOS 16兼容：立即重置选择状态，避免死锁
		if #available(iOS 17, *) {
			// iOS 17+: 延迟重置，提供更好的用户体验
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
				self._isProcessingSelection = false
			}
		} else {
			// iOS 16: 立即重置，避免异步操作导致的问题
			self._isProcessingSelection = false
		}
	}
	
	func tableView(_ tableView: UITableView, viewForHeaderInSection section: Int) -> UIView? {
		let headerView = tableView.dequeueReusableHeaderFooterView(withIdentifier: "SectionHeader")
		let title: String
		
		switch sortOption {
		case .default: title = .localized("%lld Apps", arguments: _sortedApps.count)
		case .name, .date: title = _sortedSectionTitles[section]
		}
		
		if #available(iOS 16, *) {
			headerView?.contentConfiguration = UIHostingConfiguration {
				HStack {
					Text(verbatim: title)
					Spacer()
				}
				.font(.headline)
				.padding(.vertical, 2)
			}
		} else {
			// iOS 15及以下使用传统方式
			let label = UILabel()
			label.text = title
			label.font = UIFont.preferredFont(forTextStyle: .headline)
			label.textColor = UIColor.label
			label.translatesAutoresizingMaskIntoConstraints = false
			
			// 移除旧的子视图
			headerView?.contentView.subviews.forEach { $0.removeFromSuperview() }
			headerView?.contentView.addSubview(label)
			
			NSLayoutConstraint.activate([
				label.leadingAnchor.constraint(equalTo: headerView!.contentView.leadingAnchor, constant: 16),
				label.trailingAnchor.constraint(equalTo: headerView!.contentView.trailingAnchor, constant: -16),
				label.centerYAnchor.constraint(equalTo: headerView!.contentView.centerYAnchor)
			])
		}
		
		return headerView
	}
	
	func sectionIndexTitles(for tableView: UITableView) -> [String]? {
		sortOption == .name ? _sortedSectionTitles : nil
	}
	
	func tableView(_ tableView: UITableView, sectionForSectionIndexTitle title: String, at index: Int) -> Int {
		_sortedSectionTitles.firstIndex(of: title) ?? 0
	}
	
	func tableView(_ tableView: UITableView, contextMenuConfigurationForRowAt indexPath: IndexPath, point: CGPoint) -> UIContextMenuConfiguration? {
		let entry: (source: ASRepository, app: ASRepository.App)
		switch sortOption {
		case .default: entry = _sortedApps[indexPath.row]
		case .name: entry = _groupedAppsByNameFirstLetter[_sortedSectionTitles[indexPath.section]]?[indexPath.row] ?? _sortedApps[indexPath.row]
		case .date: entry = _groupedAppsByDate[_sortedSectionTitles[indexPath.section]]?[indexPath.row] ?? _sortedApps[indexPath.row]
		}
		
		return UIContextMenuConfiguration(
			identifier: nil,
			previewProvider: nil
		) { _ in
			let versionsMenu = UIMenu(
				title: .localized("Copy Download URLs"),
				image: UIImage(systemName: "list.bullet"),
				children: self._contextActions(for: entry.app, with: { version in
					UIPasteboard.general.string = version?.absoluteString
				}, image: UIImage(systemName: "doc.on.clipboard"))
			)
			
			let downloadsMenu = UIMenu(
				title: .localized("Previous Versions"),
				image: UIImage(systemName: "square.and.arrow.down.on.square"),
				children: self._contextActions(for: entry.app, with: { version in
					if let url = version {
						_ = DownloadManager.shared.startDownload(
							from: url,
							id: entry.app.currentUniqueId
						)
					}
				}, image: UIImage(systemName: "arrow.down"))
			)
			
			return UIMenu(children: [downloadsMenu, versionsMenu])
		}
	}
	
	// MARK: Actions
	
	private func _contextActions(
		for app: ASRepository.App,
		with action: @escaping (URL?) -> Void,
		image: UIImage?
	) -> [UIAction] {
		if let versions = app.versions, !versions.isEmpty {
			return versions.map { version in
				UIAction(
					title: version.version,
					image: image
				) { _ in
					action(version.downloadURL)
				}
			}
		} else {
			return [
				UIAction(
					title: app.currentVersion ?? "",
					image: image
				) { _ in
					action(app.currentDownloadUrl)
				}
			]
		}
	}
	
	@objc func refreshData() {
		print("🔍 SourceAppsTableRepresentableView: 下拉刷新数据")
		onRefresh?()
		
		// 结束刷新动画
		DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
			self.uiTableView?.refreshControl?.endRefreshing()
		}
	}
}}
