//
//  IPAHandler.swift
//  Feather
//
//  Created by samara on 11.04.2025.
//

import Foundation
import Zip
import SwiftUI
import OSLog

final class AppFileHandler: NSObject, @unchecked Sendable {
	private let _fileManager = FileManager.default
	private let _uuid = UUID().uuidString
	private let _uniqueWorkDir: URL
	var uniqueWorkDirPayload: URL?

	private var _ipa: URL
	private let _install: Bool
	private let _download: Download?
	
	init(
		file ipa: URL,
		install: Bool = false,
		download: Download? = nil
	) {
		self._ipa = ipa
		self._install = install
		self._download = download
		self._uniqueWorkDir = _fileManager.temporaryDirectory
			.appendingPathComponent("FeatherImport_\(_uuid)", isDirectory: true)
		
		super.init()
		Logger.misc.debug("Import initiated for: \(self._ipa.lastPathComponent) with ID: \(self._uuid)")
	}
	
	func copy() async throws {
		try _fileManager.createDirectoryIfNeeded(at: _uniqueWorkDir)
		
		let destinationURL = _uniqueWorkDir.appendingPathComponent(_ipa.lastPathComponent)

		try _fileManager.removeFileIfNeeded(at: destinationURL)
		
		try _fileManager.copyItem(at: _ipa, to: destinationURL)
		_ipa = destinationURL
		Logger.misc.info("[\(self._uuid)] File copied to: \(self._ipa.path)")
	}
	
	func extract() async throws {
		if _ipa.pathExtension == "ipa" {
			Zip.addCustomFileExtension("ipa")
		}
		if _ipa.pathExtension == "tipa" {
			Zip.addCustomFileExtension("tipa")
		}
		
		let download = self._download
		
		try await withCheckedThrowingContinuation { continuation in
			DispatchQueue.global(qos: .utility).async {
				do {
					try Zip.unzipFile(
						self._ipa,
						destination: self._uniqueWorkDir,
						overwrite: true,
						password: nil,
						progress: { progress in
							if let download = download {
								DispatchQueue.main.async {
									download.unpackageProgress = progress
								}
							}
						}
					)
					
					self.uniqueWorkDirPayload = self._uniqueWorkDir.appendingPathComponent("Payload")
					continuation.resume()
				} catch {
					continuation.resume(throwing: error)
				}
			}
		}
	}
	
	func move() async throws {
		guard let payloadURL = uniqueWorkDirPayload else {
			throw ImportedFileHandlerError.payloadNotFound
		}
		
		let destinationURL = try await _directory()
		
		guard _fileManager.fileExists(atPath: payloadURL.path) else {
			throw ImportedFileHandlerError.payloadNotFound
		}
		
		try _fileManager.moveItem(at: payloadURL, to: destinationURL)
		Logger.misc.info("[\(self._uuid)] Moved Payload to: \(destinationURL.path)")
		
		try? _fileManager.removeItem(at: _uniqueWorkDir)
	}
	
	func addToDatabase() async throws {
		let app = try await _directory()
		
		guard let appUrl = _fileManager.getPath(in: app, for: "app") else {
			return
		}
		
		let bundle = Bundle(url: appUrl)
		
		// 在导入时进行完整的图标解析和缓存
		let iconFileName = await _resolveAndCacheIcon(for: appUrl)
		
		Storage.shared.addImported(
			uuid: _uuid,
			appName: bundle?.name,
			appIdentifier: bundle?.bundleIdentifier,
			appVersion: bundle?.version,
			appIcon: iconFileName
		) { _ in
			Logger.misc.info("[\(self._uuid)] Added to database with icon: \(iconFileName ?? "none")")
		}
	}
	
	/// 在导入时解析并缓存图标
	private func _resolveAndCacheIcon(for appUrl: URL) async -> String? {
		return await withCheckedContinuation { continuation in
			DispatchQueue.global(qos: .userInitiated).async {
				// 创建一个临时的AppInfoPresentable对象用于图标解析
				let tempApp = TempAppInfo(
					uuid: self._uuid,
					icon: nil as String?, // 初始为nil，让IconFinder进行完整解析
					appDirectory: appUrl.deletingLastPathComponent()
				)
				
				// 使用IconFinder进行完整的图标解析
				if let icon = IconFinder.findAppIconComplete(for: tempApp) {
					// 将解析到的图标缓存到快速缓存中
					let cacheKey = "\(self._uuid)_quick"
					IconFinder.setQuickCache(key: cacheKey, image: icon)
					
					print("🔍 AppFileHandler: 图标缓存完成，UUID: \(self._uuid)")
					
					// 延迟发送通知，确保UI已经创建
					DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
						print("🔍 AppFileHandler: 发送图标缓存更新通知，UUID: \(self._uuid)")
						NotificationCenter.default.post(
							name: .init("IconCacheUpdated"),
							object: self._uuid
						)
					}
					
					// 返回图标文件名（如果可能的话）
					let iconFileName = self._getIconFileName(from: appUrl, icon: icon)
					continuation.resume(returning: iconFileName)
				} else {
					print("🔍 AppFileHandler: 图标解析失败，UUID: \(self._uuid)")
					continuation.resume(returning: nil)
				}
			}
		}
	}
	
	/// 获取图标文件名
	private func _getIconFileName(from appUrl: URL, icon: UIImage) -> String? {
		let bundle = Bundle(url: appUrl)
		
		// 首先尝试从Bundle获取
		if let iconFileName = bundle?.iconFileName {
			return iconFileName
		}
		
		// 如果Bundle没有，尝试从常见文件名中查找
		let commonNames = [
			// 标准AppIcon变体
			"AppIcon", "AppIcon60x60", "AppIcon@2x", "AppIcon@3x",
			"AppIcon-60", "AppIcon-60@2x", "AppIcon-60@3x",
			"AppIcon-76", "AppIcon-76@2x",
			"AppIcon-83.5@2x", "AppIcon-1024",
			
			// 通用Icon变体
			"Icon", "Icon@2x", "Icon@3x",
			"icon", "icon@2x", "icon@3x",
			"ICON", "ICON@2x", "ICON@3x",
			
			// 其他常见命名
			"App", "App@2x", "App@3x",
			"app", "app@2x", "app@3x",
			"Logo", "Logo@2x", "Logo@3x",
			"logo", "logo@2x", "logo@3x",
			
			// 尺寸特定命名
			"Icon-29", "Icon-29@2x", "Icon-29@3x",
			"Icon-40", "Icon-40@2x", "Icon-40@3x",
			"Icon-50", "Icon-50@2x",
			"Icon-57", "Icon-57@2x",
			"Icon-72", "Icon-72@2x",
			"Icon-76", "Icon-76@2x",
			"Icon-83.5", "Icon-83.5@2x",
			"Icon-1024",
			
			// 特殊变体
			"Default", "Default@2x", "Default@3x",
			"default", "default@2x", "default@3x",
			"Main", "Main@2x", "Main@3x",
			"main", "main@2x", "main@3x"
		]
		for name in commonNames {
			let iconPath = appUrl.appendingPathComponent(name)
			if FileManager.default.fileExists(atPath: iconPath.path) {
				return name
			}
			let pngPath = iconPath.appendingPathExtension("png")
			if FileManager.default.fileExists(atPath: pngPath.path) {
				return "\(name).png"
			}
		}
		
		// 如果都找不到，返回一个默认名称
		return "AppIcon"
	}
	
	private func _directory() async throws -> URL {
		// Documents/Feather/Unsigned/\(UUID)
		_fileManager.unsigned(_uuid)
	}
	
	func clean() async throws {
		try _fileManager.removeFileIfNeeded(at: _uniqueWorkDir)
	}
}

private enum ImportedFileHandlerError: Error {
	case payloadNotFound
}
