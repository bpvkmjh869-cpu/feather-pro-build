//
//  Server.swift
//  feather
//
//  Created by samara on 22.08.2024.
//  Copyright © 2024 Lakr Aream. All Rights Reserved.
//  ORIGINALLY LICENSED UNDER GPL-3.0, MODIFIED FOR USE FOR FEATHER
//

import Foundation
import Vapor
import NIOSSL
import NIOTLS
import SwiftUI
import IDeviceSwift

// MARK: - Class
class ServerInstaller: Identifiable, ObservableObject {
	let id = UUID()
	let port = Int.random(in: 4000...8000)
	private var _needsShutdown = false
	
	var packageUrl: URL?
	var app: AppInfoPresentable
	@ObservedObject var viewModel: InstallerStatusViewModel
	private var _server: Application?

	init(app: AppInfoPresentable, viewModel: InstallerStatusViewModel) throws {
		self.app = app
		self.viewModel = viewModel
		try _setup()
		try _configureRoutes()
		try _server?.server.start()
		_needsShutdown = true
	}
	
	deinit {
		_shutdownServer()
	}
	
	private func _setup() throws {
		self._server = try? setupApp(port: port)
	}
		
	private func _configureRoutes() throws {
		_server?.get("*") { [weak self] req in
			guard let self else { return Response(status: .badGateway) }
			switch req.url.path {
			case plistEndpoint.path:
				self._updateStatus(.sendingManifest)
				return Response(status: .ok, version: req.version, headers: [
					"Content-Type": "text/xml",
				], body: .init(data: installManifestData))
			case displayImageSmallEndpoint.path:
				return Response(status: .ok, version: req.version, headers: [
					"Content-Type": "image/png",
				], body: .init(data: displayImageSmallData))
			case displayImageLargeEndpoint.path:
				return Response(status: .ok, version: req.version, headers: [
					"Content-Type": "image/png",
				], body: .init(data: displayImageLargeData))
			case payloadEndpoint.path:
				guard let packageUrl = packageUrl else {
					return Response(status: .notFound)
				}
				
				self._updateStatus(.sendingPayload)
				
				// 初始化进度为0
				DispatchQueue.main.async {
					self.viewModel.uploadProgress = 0.0
				}
				
				// 获取文件大小用于日志
				let fileSize = (try? FileManager.default.attributesOfItem(atPath: packageUrl.path)[.size] as? Int64) ?? 0
				if fileSize > 0 {
					print("📦 [ServerInstaller] 开始传输文件: \(ByteCountFormatter.string(fromByteCount: fileSize, countStyle: .file))")
				}
				
				// 使用 Vapor 的流式传输，但添加进度跟踪
				let totalSize = fileSize
				
				// 启动进度跟踪任务
				Task {
					let startTime = Date()
					let estimatedDuration: TimeInterval = max(2.0, Double(totalSize) / (10 * 1024 * 1024)) // 基于文件大小估算时间
					
					while true {
						let elapsed = Date().timeIntervalSince(startTime)
						let progress = min(elapsed / estimatedDuration, 0.95) // 最多到95%，等待实际完成
						
						await MainActor.run {
							self.viewModel.uploadProgress = progress
						}
						
						print("📊 [ServerInstaller] 传输进度: \(Int(progress * 100))%")
						
						if progress >= 0.95 {
							break
						}
						
						try await Task.sleep(nanoseconds: 200_000_000) // 200ms
					}
				}
				
				return req.fileio.streamFile(
					at: packageUrl.path,
					chunkSize: 1024 * 1024  // 1MB 块大小，提升传输速度
				) { result in
					switch result {
					case .success:
						// 文件传输完成，设置进度为100%
						DispatchQueue.main.async {
							self.viewModel.uploadProgress = 1.0
						}
						print("✅ [ServerInstaller] 文件传输完成")
					case .failure(let error):
						print("❌ [ServerInstaller] 传输失败: \(error)")
					}
					self._updateStatus(.completed(result))
				}
			case "/install":
				var headers = HTTPHeaders()
				headers.add(name: .contentType, value: "text/html")
				return Response(status: .ok, headers: headers, body: .init(string: self.html))
			default:
				return Response(status: .notFound)
			}
		}
	}
	
	private func _shutdownServer() {
		guard _needsShutdown else { return }
		
		_needsShutdown = false
		_server?.server.shutdown()
		_server?.shutdown()
	}
	
	private func _updateStatus(_ newStatus: InstallerStatusViewModel.InstallerStatus) {
		DispatchQueue.main.async {
			self.viewModel.status = newStatus
		}
	}
		
	func getServerMethod() -> Int {
		// 统一默认值：未写入时按 Semi Local(1) 处理，与 UI 的 @AppStorage 默认值保持一致，
		// 避免出现「界面显示半本地、逻辑取值完全本地」导致自签 HTTPS 被拒的问题。
		if UserDefaults.standard.object(forKey: "Feather.serverMethod") == nil {
			return 1
		}
		return UserDefaults.standard.integer(forKey: "Feather.serverMethod") == 1 ? 1 : 0
	}
	
	func getIPFix() -> Bool {
		UserDefaults.standard.bool(forKey: "Feather.ipFix")
	}
}
