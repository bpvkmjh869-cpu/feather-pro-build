//
//  SourcesViewModel.swift
//  Feather
//
//  Created by samara on 30.04.2025.
//

import Foundation
import AltSourceKit
import SwiftUI
import UIKit
import NimbleJSON

// MARK: - Cache Model
struct CachedRepositoryData {
	let repository: ASRepository
	let timestamp: Date
	let sourceURL: String
	
	var isExpired: Bool {
		Date().timeIntervalSince(timestamp) > 30 * 60 // 30分钟过期
	}
}

// MARK: - Class
final class SourcesViewModel: ObservableObject {
	static let shared = SourcesViewModel()

	// 使用统一的 UDID 管理器获取设备 UDID
	private func _getUDID() -> String? {
		let udid = UDIDManager.shared.getDeviceUDID()
		return udid.isEmpty ? nil : udid
	}
	
	typealias RepositoryDataHandler = Result<ASRepository, Error>
	
	private let _dataService = NBFetchService()
	
	// 缓存管理
	private var _cache: [String: CachedRepositoryData] = [:]
	private let _cacheQueue = DispatchQueue(label: "SourcesViewModel.cache", attributes: .concurrent)
	private var _cacheCleanupTimer: Timer?
	
	var isFinished = true
	@Published var sources: [AltSource: ASRepository] = [:]
	
	// MARK: - Initialization
	init() {
		_setupCacheCleanupTimer()
	}
	
	deinit {
		_cacheCleanupTimer?.invalidate()
	}
	
	// MARK: - Cache Methods
	private func _setupCacheCleanupTimer() {
		// 每10分钟自动清理一次过期缓存
		_cacheCleanupTimer = Timer.scheduledTimer(withTimeInterval: 10 * 60, repeats: true) { [weak self] _ in
			self?._clearExpiredCache()
		}
	}
	
	private func _getCacheKey(for source: AltSource) -> String {
		guard let url = source.sourceURL else { return "" }
		let udid = _getUDID() ?? ""
		return "\(url.absoluteString)_\(udid)"
	}
	
	private func _getCachedRepository(for source: AltSource) -> ASRepository? {
		let cacheKey = _getCacheKey(for: source)
		return _cacheQueue.sync {
			guard let cached = _cache[cacheKey], !cached.isExpired else {
				return nil
			}
			print("🔍 SourcesViewModel: 使用缓存数据 - \(source.name ?? "未知源")")
			return cached.repository
		}
	}
	
	private func _setCachedRepository(_ repository: ASRepository, for source: AltSource) {
		let cacheKey = _getCacheKey(for: source)
		let cached = CachedRepositoryData(
			repository: repository,
			timestamp: Date(),
			sourceURL: source.sourceURL?.absoluteString ?? ""
		)
		_cacheQueue.async(flags: .barrier) {
			self._cache[cacheKey] = cached
			print("🔍 SourcesViewModel: 缓存数据已保存 - \(source.name ?? "未知源")")
		}
	}
	
	private func _clearExpiredCache() {
		_cacheQueue.async(flags: .barrier) {
			let expiredKeys = self._cache.keys.filter { key in
				self._cache[key]?.isExpired == true
			}
			for key in expiredKeys {
				self._cache.removeValue(forKey: key)
			}
			if !expiredKeys.isEmpty {
				print("🔍 SourcesViewModel: 清理过期缓存，数量: \(expiredKeys.count)")
			}
		}
	}
	
	// 公共方法：手动清理所有缓存
	func clearAllCache() {
		_cacheQueue.async(flags: .barrier) {
			let count = self._cache.count
			self._cache.removeAll()
			print("🔍 SourcesViewModel: 手动清理所有缓存，数量: \(count)")
		}
	}
	
	func fetchSources(_ sources: FetchedResults<AltSource>, refresh: Bool = false, batchSize: Int = 4) async {
		print("🔍 SourcesViewModel: fetchSources 开始 - 源数量: \(sources.count), 刷新: \(refresh)")
		
		guard isFinished else { 
			print("🔍 SourcesViewModel: 已有请求在进行中，跳过")
			return 
		}
		
		// 清理过期缓存
		_clearExpiredCache()
		
		// check if sources to be fetched are the same as before, if yes, return
		// also skip check if refresh is true
		if !refresh, sources.allSatisfy({ self.sources[$0] != nil }) { 
			print("🔍 SourcesViewModel: 所有源都已缓存，跳过加载")
			return 
		}
		
		print("🔍 SourcesViewModel: 开始批量加载数据，批次大小: \(batchSize)")
		
		// isfinished is used to prevent multiple fetches at the same time
		isFinished = false
		defer { 
			isFinished = true
			print("🔍 SourcesViewModel: 数据加载完成")
		}
		
		await MainActor.run {
			print("🔍 SourcesViewModel: 清空现有sources")
			self.sources = [:]
		}
		
		let sourcesArray = Array(sources)
		
		for startIndex in stride(from: 0, to: sourcesArray.count, by: batchSize) {
			let endIndex = min(startIndex + batchSize, sourcesArray.count)
			let batch = sourcesArray[startIndex..<endIndex]
			
			let batchResults = await withTaskGroup(of: (AltSource, ASRepository?).self, returning: [AltSource: ASRepository].self) { group in
				for source in batch {
					group.addTask {
						// 如果不是强制刷新，先尝试从缓存获取
						if !refresh {
							if let cachedRepo = self._getCachedRepository(for: source) {
								return (source, cachedRepo)
							}
						}
						
						guard let url = source.sourceURL else {
							return (source, nil)
						}
						// 统一为源请求追加 udid 参数
						let finalURL: URL = {
							guard let udid = self._getUDID(), !udid.isEmpty,
							      var comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
								return url
							}
							var items = comps.queryItems ?? []
							let hasUDID = items.contains { $0.name.lowercased() == "udid" }
							if !hasUDID {
								items.append(URLQueryItem(name: "udid", value: udid))
								comps.queryItems = items
							}
							return comps.url ?? url
						}()

						return await withCheckedContinuation { continuation in
							print("🔍 SourcesViewModel: 从网络获取数据 - \(source.name ?? "未知源")")
							self._dataService.fetch(from: finalURL) { (result: RepositoryDataHandler) in
								switch result {
								case .success(let repo):
									// 缓存成功获取的数据
									self._setCachedRepository(repo, for: source)
									continuation.resume(returning: (source, repo))
								case .failure(_):
									continuation.resume(returning: (source, nil))
								}
							}
						}
					}
				}
				
				var results = [AltSource: ASRepository]()
				for await (source, repo) in group {
					if let repo {
						results[source] = repo
					}
				}
				return results
			}
			
			await MainActor.run {
				for (source, repo) in batchResults {
					self.sources[source] = repo
				}
			}
		}
	}

	// 支持以 [AltSource] 直接拉取（用于非@FetchRequest场景）
	func fetchSources(_ list: [AltSource], refresh: Bool = false, batchSize: Int = 4) async {
		guard isFinished else { return }
		
		// 清理过期缓存
		_clearExpiredCache()
		
		if !refresh, list.allSatisfy({ self.sources[$0] != nil }) { return }
		isFinished = false
		defer { isFinished = true }
		await MainActor.run { self.sources = [:] }
		let sourcesArray = list
		for startIndex in stride(from: 0, to: sourcesArray.count, by: batchSize) {
			let endIndex = min(startIndex + batchSize, sourcesArray.count)
			let batch = sourcesArray[startIndex..<endIndex]
			let batchResults = await withTaskGroup(of: (AltSource, ASRepository?).self, returning: [AltSource: ASRepository].self) { group in
				for source in batch {
					group.addTask {
						// 如果不是强制刷新，先尝试从缓存获取
						if !refresh {
							if let cachedRepo = self._getCachedRepository(for: source) {
								return (source, cachedRepo)
							}
						}
						
						guard let url = source.sourceURL else { return (source, nil) }
						let finalURL: URL = {
							guard let udid = self._getUDID(), !udid.isEmpty,
							      var comps = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url }
							var items = comps.queryItems ?? []
							let hasUDID = items.contains { $0.name.lowercased() == "udid" }
							if !hasUDID { items.append(URLQueryItem(name: "udid", value: udid)); comps.queryItems = items }
							return comps.url ?? url
						}()
						return await withCheckedContinuation { continuation in
							print("🔍 SourcesViewModel: 从网络获取数据 - \(source.name ?? "未知源")")
							self._dataService.fetch(from: finalURL) { (result: RepositoryDataHandler) in
								switch result {
								case .success(let repo): 
									// 缓存成功获取的数据
									self._setCachedRepository(repo, for: source)
									continuation.resume(returning: (source, repo))
								case .failure(_): continuation.resume(returning: (source, nil))
								}
							}
						}
					}
				}
				var results = [AltSource: ASRepository]()
				for await (source, repo) in group {
					if let repo { results[source] = repo }
				}
				return results
			}
			await MainActor.run {
				for (source, repo) in batchResults { self.sources[source] = repo }
			}
		}
	}
}
