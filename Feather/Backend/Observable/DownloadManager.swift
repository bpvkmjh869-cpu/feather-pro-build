//
//  enum.swift
//  Feather
//
//  Created by samara on 3.05.2025.
//

import Foundation
import Combine
import UIKit.UIImpactFeedbackGenerator

class Download: Identifiable, ObservableObject, @unchecked Sendable {
	@Published var progress: Double = 0.0
	@Published var bytesDownloaded: Int64 = 0
	@Published var totalBytes: Int64 = 0
	@Published var unpackageProgress: Double = 0.0
	@Published var state: DownloadState = .waiting
	let createdAt: Date = Date()
	var finishedAt: Date?
	
	var overallProgress: Double {
		onlyArchiving
		? unpackageProgress
		: (0.3 * unpackageProgress) + (0.7 * progress)
	}
	
    var task: URLSessionDownloadTask?
    var resumeData: Data?
	
	let id: String
	let url: URL
	let fileName: String
	let onlyArchiving: Bool
    
    init(
		id: String,
		url: URL,
		onlyArchiving: Bool = false
	) {
		self.id = id
        self.url = url
		self.onlyArchiving = onlyArchiving
        self.fileName = url.lastPathComponent
    }
}

enum DownloadState: String, Codable {
	case waiting
	case downloading
	case completed
	case failed
}

private struct StoredDownload: Codable {
	let id: String
	let url: String
	let fileName: String
	let onlyArchiving: Bool
	let progress: Double
	let bytesDownloaded: Int64
	let totalBytes: Int64
	let state: DownloadState
	let createdAt: Date
	let finishedAt: Date?
	let resumeData: Data? // 添加resumeData字段
}

class DownloadManager: NSObject, ObservableObject {
	static let shared = DownloadManager()
	
    @Published var downloads: [Download] = []
    private let _defaults = UserDefaults.standard
	private let _storageKey = "Feather.downloads.records"
	
	var manualDownloads: [Download] {
		downloads.filter { isManualDownload($0.id) }
	}
	
    private var _session: URLSession!
    
    override init() {
        super.init()
        let configuration = URLSessionConfiguration.default
		configuration.httpMaximumConnectionsPerHost = maxConcurrency
        _session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
		_loadDownloads()
    }
    
    func startDownload(
		from url: URL,
		id: String = UUID().uuidString
	) -> Download {
		if let existingDownload = downloads.first(where: { $0.id == id }) {
			// 如果已有相同ID记录但没有任务，直接创建新任务并启动；否则尝试恢复
			if existingDownload.task == nil {
				let task = _session.downloadTask(with: url)
				existingDownload.task = task
				existingDownload.state = .downloading
				task.resume()
				_saveDownloads()
				// 触发DownloadManager的UI更新
				objectWillChange.send()
			} else {
				resumeDownload(existingDownload)
			}
			return existingDownload
		}
		
		let download = Download(id: id, url: url)
		
		let task = _session.downloadTask(with: url)
		download.task = task
		download.state = .downloading
		task.resume()
		
		downloads.append(download)
		_saveDownloads()
		// 触发DownloadManager的UI更新
		objectWillChange.send()
		return download
	}
	
	func startArchive(
		from url: URL,
		id: String = UUID().uuidString
	) -> Download {
		let download = Download(id: id, url: url, onlyArchiving: true)
		downloads.append(download)
		// 触发DownloadManager的UI更新
		objectWillChange.send()
		return download
	}
    
    func resumeDownload(_ download: Download) {
        if let resumeData = download.resumeData {
            let task = _session.downloadTask(withResumeData: resumeData)
            download.task = task
            task.resume()
        } else if let url = download.task?.originalRequest?.url {
            let task = _session.downloadTask(with: url)
            download.task = task
            task.resume()
        } else {
            // 无任务与resumeData时，使用自身url新建任务
            let task = _session.downloadTask(with: download.url)
            download.task = task
            task.resume()
        }
        download.state = .downloading
        _saveDownloads()
        // 触发DownloadManager的UI更新
        objectWillChange.send()
    }
    
    func cancelDownload(_ download: Download) {
        download.task?.cancel()
        
        if let index = downloads.firstIndex(where: { $0.id == download.id }) {
            downloads[index].state = .failed
        }
        _saveDownloads()
        // 触发DownloadManager的UI更新
        objectWillChange.send()
    }
    
	func isManualDownload(_ string: String) -> Bool {
		return string.contains("FeatherManualDownload")
	}
	
	func getDownload(by id: String) -> Download? {
		return downloads.first(where: { $0.id == id })
	}
	
	func getDownloadIndex(by id: String) -> Int? {
		return downloads.firstIndex(where: { $0.id == id })
	}
	
	func getDownloadTask(by task: URLSessionDownloadTask) -> Download? {
		return downloads.first(where: { $0.task == task })
	}

	func removeRecord(_ download: Download) {
		if let index = downloads.firstIndex(where: { $0.id == download.id }) {
			downloads.remove(at: index)
			_saveDownloads()
			// 触发DownloadManager的UI更新
			objectWillChange.send()
		}
	}
 
	// MARK: Settings bridge
	var maxConcurrency: Int {
		get { max(1, _defaults.integer(forKey: "Feather.download.maxConcurrency")) }
		set { _defaults.set(newValue, forKey: "Feather.download.maxConcurrency") }
	}
	var speedLimitKBps: Int {
		get { _defaults.integer(forKey: "Feather.download.speedLimitKBps") }
		set { _defaults.set(newValue, forKey: "Feather.download.speedLimitKBps") }
	}
	var autoImport: Bool {
		get { _defaults.object(forKey: "Feather.download.autoImport") as? Bool ?? true }
		set { _defaults.set(newValue, forKey: "Feather.download.autoImport") }
	}
	var autoDeleteAfterImport: Bool {
		get { _defaults.object(forKey: "Feather.download.autoDeleteAfterImport") as? Bool ?? false }
		set { _defaults.set(newValue, forKey: "Feather.download.autoDeleteAfterImport") }
	}
	

}

extension DownloadManager: URLSessionDownloadDelegate {
	
	func handlePachageFile(url: URL, dl: Download) throws {
		FR.handlePackageFile(url, download: dl) { err in
			if err != nil {
				let generator = UINotificationFeedbackGenerator()
				generator.notificationOccurred(.error)
			}
			
			// 导入完成后，如果启用了自动删除，则删除文件
			if err == nil && self.autoDeleteAfterImport {
				do {
					try FileManager.default.removeItem(at: url)
					print("🔍 DownloadManager: 导入完成后自动删除文件: \(url.lastPathComponent)")
				} catch {
					print("🔍 DownloadManager: 删除文件失败: \(error.localizedDescription)")
				}
			}
			
			DispatchQueue.main.async {
				if let index = DownloadManager.shared.getDownloadIndex(by: dl.id) {
					DownloadManager.shared.downloads[index].state = err == nil ? .completed : .failed
					DownloadManager.shared.downloads[index].finishedAt = Date()
					DownloadManager.shared._saveDownloads()
					// 触发DownloadManager的UI更新
					DownloadManager.shared.objectWillChange.send()
				}
			}
		}
	}
	
	// MARK: - File Type Validation
	private func _isValidPackageFile(_ url: URL) -> Bool {
		let pathExtension = url.pathExtension.lowercased()
		let validPackageExtensions = ["ipa", "tipa", "zip", "dmg", "pkg", "deb", "apk"]
		
		// 排除页面文件类型
		let pageExtensions = ["php", "html", "htm", "asp", "aspx", "jsp", "py", "rb", "go", "js", "css", "xml", "json"]
		if pageExtensions.contains(pathExtension) {
			print("🔍 DownloadManager: 跳过页面文件: \(url.lastPathComponent)")
			return false
		}
		
		// 检查是否是有效的包文件
		let isValid = validPackageExtensions.contains(pathExtension)
		if !isValid {
			print("🔍 DownloadManager: 跳过不支持的文件类型: \(url.lastPathComponent)")
		}
		
		return isValid
	}
	
	func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
		guard let download = getDownloadTask(by: downloadTask) else { return }
		
		let tempDirectory = FileManager.default.temporaryDirectory
		let customTempDir = tempDirectory.appendingPathComponent("FeatherDownloads", isDirectory: true)
		
		do {
			try FileManager.default.createDirectoryIfNeeded(at: customTempDir)
			
			// Use the server-suggested filename if available, otherwise fallback
			let suggestedFileName = downloadTask.response?.suggestedFilename ?? download.fileName
			let tempURL = customTempDir.appendingPathComponent(suggestedFileName)
			
			try FileManager.default.removeFileIfNeeded(at: tempURL)
			try FileManager.default.moveItem(at: location, to: tempURL)
			
			// Always place into Documents/Downloads first
			let downloadsDir = URL.documentsDirectory.appendingPathComponent("Downloads", isDirectory: true)
			try? FileManager.default.createDirectoryIfNeeded(at: downloadsDir)
			let finalURL = downloadsDir.appendingPathComponent(tempURL.lastPathComponent)
			try? FileManager.default.removeFileIfNeeded(at: finalURL)
			try? FileManager.default.moveItem(at: tempURL, to: finalURL)
			
			if autoImport && _isValidPackageFile(finalURL) {
				try handlePachageFile(url: finalURL, dl: download)
				// 注意：autoDeleteAfterImport 的逻辑在 handlePachageFile 的回调中处理
			}
			DispatchQueue.main.async {
				if let index = self.getDownloadIndex(by: download.id) {
					self.downloads[index].progress = 1.0
					self.downloads[index].bytesDownloaded = self.downloads[index].totalBytes
					self.downloads[index].state = .completed
					self.downloads[index].finishedAt = Date()
					self._saveDownloads()
					// 触发DownloadManager的UI更新
					self.objectWillChange.send()
				}
			}
		} catch {
			print("Error handling downloaded file: \(error.localizedDescription)")
		}
	}
    
    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didWriteData bytesWritten: Int64, totalBytesWritten: Int64, totalBytesExpectedToWrite: Int64) {
        guard let download = getDownloadTask(by: downloadTask) else { return }
        
        DispatchQueue.main.async {
            download.progress = totalBytesExpectedToWrite > 0
            ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
            : 0
            download.bytesDownloaded = totalBytesWritten
            download.totalBytes = totalBytesExpectedToWrite
            download.state = .downloading
            self._saveDownloads()
            // 触发DownloadManager的UI更新
            self.objectWillChange.send()
        }
    }
    
    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard
            let error = error,
            let downloadTask = task as? URLSessionDownloadTask,
            let download = getDownloadTask(by: downloadTask)
        else {
            return
        }
        
        DispatchQueue.main.async {
            if let index = self.getDownloadIndex(by: download.id) {
                self.downloads[index].state = .failed
                self.downloads[index].finishedAt = Date()
                self._saveDownloads()
                // 触发DownloadManager的UI更新
                self.objectWillChange.send()
            }
        }
    }
}

// MARK: - Persistence
private extension DownloadManager {
	func _saveDownloads() {
		let stored: [StoredDownload] = downloads.map { d in
			StoredDownload(
				id: d.id,
				url: d.url.absoluteString,
				fileName: d.fileName,
				onlyArchiving: d.onlyArchiving,
				progress: d.progress,
				bytesDownloaded: d.bytesDownloaded,
				totalBytes: d.totalBytes,
				state: d.state,
				createdAt: d.createdAt,
				finishedAt: d.finishedAt,
				resumeData: d.resumeData
			)
		}
		if let data = try? JSONEncoder().encode(stored) {
			_defaults.set(data, forKey: _storageKey)
		}
	}
	
	func _loadDownloads() {
		guard let data = _defaults.data(forKey: _storageKey),
			  let stored = try? JSONDecoder().decode([StoredDownload].self, from: data) else { return }
		self.downloads = stored.map { s in
			let d = Download(id: s.id, url: URL(string: s.url) ?? URL(fileURLWithPath: "/"), onlyArchiving: s.onlyArchiving)
			d.progress = s.progress
			d.bytesDownloaded = s.bytesDownloaded
			d.totalBytes = s.totalBytes
			d.state = s.state
			d.finishedAt = s.finishedAt
			d.resumeData = s.resumeData
			return d
		}
	}
}
