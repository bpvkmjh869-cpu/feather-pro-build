//
//  SourcesAddView.swift
//  Feather
//
//  Created by samara on 1.05.2025.
//

import SwiftUI
import NimbleViews
import AltSourceKit
import NimbleJSON
import OSLog
import UIKit.UIImpactFeedbackGenerator
import UIKit

// MARK: - Models
struct RecommendedSource: Codable {
	let name: String
	let url: String
	let isForceRecommended: Bool?
}

// MARK: - Blacklist helpers
extension SourcesAddView {
	private func _saveWithBlacklistCheck() async {
		if _isChecking { return }
		_isChecking = true
		let url = _sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
		Logger.misc.info("[AddSource] Save tapped with URL: \(url)")
		guard !url.isEmpty else { return }
		if await _isSourceBlacklisted(urlString: url) {
			Logger.misc.warning("[AddSource] URL is blacklisted, blocking add: \(url)")
			await _presentBlacklist(reasonPrefix: "黑名单源禁止增加")
			return
		}
		Logger.misc.info("[AddSource] URL not blacklisted, proceeding to add: \(url)")
		FR.handleSource(url) {
			dismiss()
		}
		_isChecking = false
	}

	private func _addRecommendedSource(url: URL, repo: ASRepository) async {
		Logger.misc.info("[AddSource-Recommend] Add tapped for URL: \(url.absoluteString)")
		if await _isSourceBlacklisted(urlString: url.absoluteString) {
			Logger.misc.warning("[AddSource-Recommend] URL is blacklisted, blocking add: \(url.absoluteString)")
			await _presentBlacklist(reasonPrefix: "黑名单源禁止增加")
			return
		}
		Logger.misc.info("[AddSource-Recommend] URL not blacklisted, adding: \(url.absoluteString)")
		Storage.shared.addSource(url, repository: repo) { _ in
			_refreshFilteredRecommendedSourcesData()
		}
	}

	private func _isSourceBlacklisted(urlString: String) async -> Bool {
		guard let apiURL = APIConfig.getCheckSourceURL() else {
			Logger.misc.error("[BlacklistCheck] Missing check-source URL, skip blacklist check (allowing add)")
			return false
		}
		var request = URLRequest(url: apiURL, timeoutInterval: 8)
		request.httpMethod = "POST"
		request.setValue("application/json", forHTTPHeaderField: "Content-Type")
		request.httpBody = try? JSONSerialization.data(withJSONObject: ["url": urlString])
		// 执行两次（快速重试）
		for attempt in 1...2 {
			do {
			Logger.misc.info("[BlacklistCheck] POST \(apiURL.absoluteString) body.url=\(urlString)")
			let (data, response) = try await URLSession.shared.data(for: request)
			if let http = response as? HTTPURLResponse {
				Logger.misc.info("[BlacklistCheck] HTTP \(http.statusCode)")
			}
			let resp = try JSONDecoder().decode(APIResponse<CheckSourceResponse>.self, from: data)
			Logger.misc.info("[BlacklistCheck] success=\(resp.success), data.blacklisted=\(String(describing: resp.data?.blacklisted)), reason=\(resp.data?.reason ?? "-")")
			if resp.success, let d = resp.data, d.blacklisted {
				_blacklistMessage = d.reason ?? "黑名单源"
				return true
			}
			// success 且不在黑名单
			return false
		} catch {
			Logger.misc.error("[BlacklistCheck] Attempt #\(attempt) failed: \(error.localizedDescription)")
			if attempt == 2 {
				_blacklistMessage = "网络异常，暂未校验黑名单（已放行）"
				return false
			}
		}
		}
		return false
	}

	@MainActor private func _presentBlacklist(reasonPrefix: String) async {
		if _isPresentingAlert { return }
		_isPresentingAlert = true
		_blacklistMessage = reasonPrefix + ( _blacklistMessage.isEmpty ? "" : "：\(_blacklistMessage)" )
		let generator = UINotificationFeedbackGenerator()
		generator.notificationOccurred(.error)
		_showBlacklistAlert = true
	}
}

struct APIResponse<T: Codable>: Codable {
	let success: Bool
	let message: String?
	let data: T?
}

struct CheckSourceResponse: Codable {
	let blacklisted: Bool
	let reason: String?
}

// MARK: - View
struct SourcesAddView: View {
	typealias RepositoryDataHandler = Result<ASRepository, Error>
	@Environment(\.dismiss) var dismiss
	@EnvironmentObject var blockState: BlockState

	private let _dataService = NBFetchService()
	
	@State private var _filteredRecommendedSourcesData: [(url: URL, data: ASRepository)] = []
	private func _refreshFilteredRecommendedSourcesData() {
		let filtered = recommendedSourcesData
			.filter { (url, data) in
				let id = data.id ?? url.absoluteString
				return !Storage.shared.sourceExists(id)
			}
			.sorted { lhs, rhs in
				let lhsName = lhs.data.name ?? ""
				let rhsName = rhs.data.name ?? ""
				return lhsName.localizedCaseInsensitiveCompare(rhsName) == .orderedAscending
			}
		_filteredRecommendedSourcesData = filtered
	}
	
	@State var recommendedSourcesData: [(url: URL, data: ASRepository)] = []
	@State private var _recommendedSources: [URL] = []
	
	@State private var _isImporting = false
	@State private var _sourceURL = ""
	@State private var _isChecking = false
	@State private var _isPresentingAlert = false
	@State private var _showBlacklistAlert = false
	@State private var _blacklistMessage = ""
	
	// MARK: Body
	var body: some View {
		NBNavigationView(.localized("Add Source"), displayMode: .inline) {
			Form {
				NBSection(.localized("Source URL")) {
					TextField(.localized("Enter Source URL"), text: $_sourceURL)
						.keyboardType(.URL)
						.textInputAutocapitalization(.never)
				} footer: {
					Text(.localized("The only supported repositories are AltStore repositories."))
					Text(verbatim: "[\(String.localized("Learn more about how to setup a repository..."))](https://faq.altstore.io/developers/make-a-source)")
				}
				
				Section {
					Button(.localized("Import"), systemImage: "square.and.arrow.down") {
						_isImporting = true
						// 异步获取粘贴板内容
						DispatchQueue.global(qos: .userInitiated).async {
							let clipboardContent = UIPasteboard.general.string
							DispatchQueue.main.async {
								_fetchImportedRepositories(clipboardContent) {
									dismiss()
								}
							}
						}
					}
					
					Button(.localized("Export"), systemImage: "doc.on.doc") {
						UIPasteboard.general.string = Storage.shared.getSources().map {
							$0.sourceURL!.absoluteString
						}.joined(separator: "\n")
						UINotificationFeedbackGenerator().notificationOccurred(.success)
						dismiss()
					}
				} footer: {
					Text(.localized("Supports importing from KravaSign/MapleSign and ESign."))
				}
				
				if !_filteredRecommendedSourcesData.isEmpty {
					NBSection(.localized("Featured")) {
						ForEach(_filteredRecommendedSourcesData, id: \.url) { (url, source) in
							VStack(alignment: .leading, spacing: 8) {
								HStack(spacing: 2) {
									FRIconCellView(
										title: source.name ?? .localized("Unknown"),
										subtitle: url.absoluteString,
										iconUrl: source.currentIconURL
									)
									Button {
										Task { await _addRecommendedSource(url: url, repo: source) }
									} label: {
										NBButton(.localized("Add"), systemImage: "arrow.down", style: .text)
									}
								}
								
								// 显示解锁状态信息
								if let message = source.message, !message.isEmpty {
									Text(message)
										.font(.caption)
										.foregroundColor(.secondary)
										.padding(.horizontal, 8)
								}
								
								// 显示收费应用信息
								let paidApps = source.apps.filter { $0.lock == "1" }
								if !paidApps.isEmpty {
									HStack {
										Image(systemName: "lock.fill")
											.foregroundColor(.orange)
											.font(.caption)
										Text("包含 \(paidApps.count) 个收费应用")
											.font(.caption)
											.foregroundColor(.orange)
									}
									.padding(.horizontal, 8)
								}
							}
						}
					} footer: {
						Text(.localized("Open an [issue](https://github.com/khcrysalis/Feather/issues) on GitHub if you want your source to be featured."))
					}
				}
			}
			.toolbar {
				NBToolbarButton(role: .cancel)
				
				if !_isImporting {
					NBToolbarButton(
						.localized("Save"),
						style: .text,
						placement: .confirmationAction,
						isDisabled: _sourceURL.isEmpty || _isChecking || blockState.isUdidBlocked
					) {
						Task { await _saveWithBlacklistCheck() }
					}
				} else {
					ToolbarItem(placement: .confirmationAction) {
						ProgressView()
					}
				}
			}
			.alert("提示", isPresented: $_showBlacklistAlert) {
				Button("好的") { _isPresentingAlert = false }
			} message: {
				Text(_blacklistMessage)
			}
			.onAppear {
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
								_sourceURL = content
							}
						}
					}
				}
			}
			.animation(.default, value: _filteredRecommendedSourcesData.map { $0.data.id ?? "" })
			.task {
				await _fetchRecommendedRepositories()
			}
		}
	}
	
	private func _fetchRecommendedRepositories() async {
		Logger.misc.info("🚀 [Sources] Starting to fetch recommended repositories...")
		
		// 首先从 API 获取推荐源列表
		Logger.misc.info("📡 [Sources] Step 1: Fetching recommended sources from API...")
		await _fetchRecommendedSourcesFromAPI()
		
		// 自动添加强制推荐的源
		Logger.misc.info("🔒 [Sources] Step 2: Adding force recommended sources...")
		await _addForceRecommendedSources()
		
		// 然后获取这些源的数据
		Logger.misc.info("📊 [Sources] Step 3: Fetching repository data...")
		let fetched = await _concurrentFetchRepositories(from: _recommendedSources)
		await MainActor.run {
			Logger.misc.info("✅ [Sources] Step 4: Updating UI with \(fetched.count) repositories")
			recommendedSourcesData = fetched
			_refreshFilteredRecommendedSourcesData()
		}
		
		Logger.misc.info("🎉 [Sources] Finished fetching all repositories")
	}
	
	private func _fetchRecommendedSourcesFromAPI() async {
		guard let apiURL = APIConfig.getRecommendedSourcesURL() else {
			Logger.misc.error("❌ [Recommended Sources] Failed to get API URL")
			return
		}
		
		do {
			let (data, _) = try await URLSession.shared.data(from: apiURL)
			let response = try JSONDecoder().decode(APIResponse<[RecommendedSource]>.self, from: data)
			
			guard response.success, let sources = response.data else {
				Logger.misc.warning("❌ [Recommended Sources] API failed: \(response.message ?? "Unknown error")")
				return
			}
			
			Logger.misc.info("✅ [Recommended Sources] API Response - Success: \(response.success), Message: \(response.message ?? "No message")")
			Logger.misc.info("📋 [Recommended Sources] Found \(sources.count) recommended sources")
			
			await MainActor.run {
				_recommendedSources = sources.compactMap { URL(string: $0.url) }
				Logger.misc.info("📋 [Recommended Sources] Added \(_recommendedSources.count) recommended sources to list")
			}
		} catch {
			Logger.misc.error("Failed to fetch recommended sources from API: \(error.localizedDescription)")
		}
	}
	
	private func _addForceRecommendedSources() async {
		Logger.misc.info("🔍 [Force Sources] Starting to fetch force recommended sources...")
		
		guard let apiURL = APIConfig.getForceRecommendedSourcesURL() else {
			Logger.misc.error("❌ [Force Sources] Failed to get API URL")
			return
		}
		
		Logger.misc.info("🌐 [Force Sources] API URL: \(apiURL.absoluteString)")
		
		do {
			Logger.misc.info("📡 [Force Sources] Making API request...")
			let (data, _) = try await URLSession.shared.data(from: apiURL)
			
			Logger.misc.info("📦 [Force Sources] Received data: \(String(data: data, encoding: .utf8) ?? "Unable to decode")")
			
			let response = try JSONDecoder().decode(APIResponse<[RecommendedSource]>.self, from: data)
			
			Logger.misc.info("✅ [Force Sources] API Response - Success: \(response.success), Message: \(response.message ?? "No message")")
			
			guard response.success, let sources = response.data else {
				Logger.misc.warning("❌ [Force Sources] API failed: \(response.message ?? "Unknown error")")
				return
			}
			
			Logger.misc.info("📋 [Force Sources] Found \(sources.count) force recommended sources")
			
			// 将强制推荐源添加到推荐源列表中
			var forceRecommendedURLs: [URL] = []
			
			// 自动添加强制推荐的源到用户设备
			for (index, source) in sources.enumerated() {
				Logger.misc.info("🔄 [Force Sources] Processing source \(index + 1)/\(sources.count): \(source.name)")
				
				guard let url = URL(string: source.url) else {
					Logger.misc.error("❌ [Force Sources] Invalid URL for source: \(source.name) - \(source.url)")
					continue
				}
				
				Logger.misc.info("🔗 [Force Sources] Valid URL: \(url.absoluteString)")
				
				// 添加到强制推荐源URL列表
				forceRecommendedURLs.append(url)
				
				// 检查源是否已存在 - 使用URL作为唯一标识符，避免因名称变化导致重复添加
				let sourceURL = url.absoluteString
				let exists = Storage.shared.sourceExistsByURL(sourceURL)
				Logger.misc.info("🔍 [Force Sources] Source URL '\(sourceURL)' exists: \(exists)")
				
				if !exists {
					Logger.misc.info("➕ [Force Sources] Adding new source: \(source.name)")
					
					// 获取源数据并添加
					await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
						Logger.misc.info("📥 [Force Sources] Fetching repository data for: \(source.name)")
						
						_dataService.fetch(from: url) { (result: Result<ASRepository, Error>) in
							switch result {
							case .success(let repo):
								Logger.misc.info("✅ [Force Sources] Successfully fetched repository: \(source.name)")
								
								// 使用源的URL作为唯一标识符来标记强制推荐源
								let sourceURL = url.absoluteString
								UserDefaults.standard.set(true, forKey: "force_recommended_source_\(sourceURL)")
								Logger.misc.info("🏷️ [Force Sources] Marked as force recommended with URL: \(sourceURL)")
								
								Storage.shared.addSource(url, repository: repo) { error in
									if let error = error {
										Logger.misc.error("❌ [Force Sources] Failed to add source \(source.name): \(error.localizedDescription)")
									} else {
										Logger.misc.info("✅ [Force Sources] Successfully added source: \(source.name)")
									}
								}
							case .failure(let error):
								Logger.misc.error("❌ [Force Sources] Failed to fetch repository \(source.name): \(error.localizedDescription)")
							}
							continuation.resume()
						}
					}
				} else {
					Logger.misc.info("⏭️ [Force Sources] Source already exists, but marked as force recommended: \(source.name)")
				}
			}
			
			Logger.misc.info("🎉 [Force Sources] Finished processing all force recommended sources")
			
			// 将强制推荐源添加到推荐源列表中，这样它们会显示在App中
			await MainActor.run {
				_recommendedSources.append(contentsOf: forceRecommendedURLs)
				Logger.misc.info("📋 [Force Sources] Added \(forceRecommendedURLs.count) force recommended sources to recommended sources list")
			}
			
		} catch {
			Logger.misc.error("❌ [Force Sources] API request failed: \(error.localizedDescription)")
		}
	}
	
	private func _fetchImportedRepositories(
		_ code: String?,
		competion: @escaping () -> Void
	) {
		guard let code else { return }
		
		let handler = ASDeobfuscator(with: code)
		let decoded = handler.decode()
		let repoUrls = decoded.compactMap { URL(string: $0) }
		guard !repoUrls.isEmpty else { return }
		
		Task {
			Logger.misc.info("[ImportSources] Decoded URLs: \(decoded)")
			// 黑名单过滤：先校验，再并发抓取
			var allowed: [URL] = []
			for url in repoUrls {
				let us = url.absoluteString
				if await _isSourceBlacklisted(urlString: us) {
					Logger.misc.warning("[ImportSources] Blocked by blacklist: \(us)")
					await _presentBlacklist(reasonPrefix: "黑名单源禁止增加")
					continue
				}
				allowed.append(url)
			}
			let fetched = await _concurrentFetchRepositories(from: allowed)
			
			let dict = Dictionary(fetched, uniquingKeysWith: { first, _ in first })

			await MainActor.run {
				Storage.shared.addSources(repos: dict) { _ in
					competion()
				}
			}
		}
	}
	
	private func _concurrentFetchRepositories(
		from urls: [URL]
	) async -> [(url: URL, data: ASRepository)] {
		var results: [(url: URL, data: ASRepository)] = []
		
		let dataService = _dataService
		
		await withTaskGroup(of: Void.self) { group in
			for url in urls {
				group.addTask {
					await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
						dataService.fetch(from: url) { (result: Result<ASRepository, Error>) in
							switch result {
							case .success(let repo):
								Task { @MainActor in
									results.append((url: url, data: repo))
								}
							case .failure(let error):
								Logger.misc.error("Failed to fetch \(url): \(error.localizedDescription)")
							}
							continuation.resume()
						}
					}
				}
			}
			await group.waitForAll()
		}
		
		return results
	}

}
