//
//  FeatherApp.swift
//  Feather
//
//  Created by samara on 10.04.2025.
//

import SwiftUI
import Nuke
import IDeviceSwift
import Security
import AltSourceKit
import NimbleJSON
import UIKit
import Network

// MARK: - 本地强制推荐源数据结构
struct LocalForceRecommendedSource {
	let name: String
	let url: String
	let description: String
	let iconURL: String?
}

// 全局拦截状态
final class BlockState: ObservableObject {
    @Published var isUdidBlocked: Bool = false
    @Published var blockReason: String = ""
    @Published var isCheckingUdid: Bool = true
}

@main
struct FeatherApp: App {
	@UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
	
	let heartbeat = HeartbeatManager.shared
	
	@StateObject var downloadManager = DownloadManager.shared
	@StateObject var blockState = BlockState()
	@StateObject var announcementManager = AnnouncementManager.shared
	@StateObject var agreementManager = AgreementManager.shared
	@StateObject var versionManager = VersionUpdateManager.shared
	@StateObject var forceUpdateService = ForceUpdateService.shared
	let storage = Storage.shared
	private let _pathMonitor = NWPathMonitor()
	private let _pathQueue = DispatchQueue(label: "feather.network.monitor")
	@State private var _udidPollTimer: Timer? = nil
	private let _persistBlockedKey = "Feather.persist.blocked"
	private let _persistReasonKey = "Feather.persist.blockReason"
	private let _persistUdidKey = "Feather.persist.udid"
	
	@ViewBuilder
	private func _mainContent() -> some View {
		VariedTabbarView()
			.environment(\.managedObjectContext, storage.context)
			.environmentObject(blockState)
			.environmentObject(announcementManager)
			.environmentObject(agreementManager)
			.environmentObject(versionManager)
			.overlay(alignment: .center) {
				AnnouncementOverlay()
			}
			.overlay(alignment: .center) {
				VersionUpdateOverlay(versionManager: versionManager)
			}
			.overlay(alignment: .center) {
				ForceUpdateOverlay()
			}
	}
	
	var body: some Scene {
		WindowGroup {
			Group {
				if agreementManager.hasAgreedToTerms {
					_mainContent()
				} else {
					// 显示协议页面
					AgreementView(agreementManager: agreementManager)
				}
			}
			.onOpenURL(perform: _handleURL)
			.transition(.move(edge: .top).combined(with: .opacity))
			.animation(.smooth, value: downloadManager.manualDownloads.description)
			.onReceive(NotificationCenter.default.publisher(for: .heartbeatInvalidHost)) { _ in
				DispatchQueue.main.async {
					UIAlertController.showAlertWithOk(
						title: "InvalidHostID",
						message: .localized("Your pairing file is invalid and is incompatible with your device, please import a valid pairing file.")
					)
				}
			}
			// 前台激活时重新校验 UDID 黑名单（支持运行期间被拉黑实时生效）
			.onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
				Task { await _checkUdidBlacklistIfNeeded() }
				// 从 Safari/设置返回时，查询描述文件是否已回传 UDID
				UDIDAcquisitionService.shared.checkIfWaiting()
			}
			// 轻量轮询（使用原生 Timer，iOS15 前台每10秒一次）
			.onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
				_udidPollTimer?.invalidate()
				_udidPollTimer = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { _ in
					Task { await _checkUdidBlacklistIfNeeded(force: true) }
				}
				RunLoop.main.add(_udidPollTimer!, forMode: .common)
				// 立即触发一次
				Task { await _checkUdidBlacklistIfNeeded(force: true) }
			}
			.onReceive(NotificationCenter.default.publisher(for: UIApplication.willResignActiveNotification)) { _ in
				_udidPollTimer?.invalidate(); _udidPollTimer = nil
			}
			// dear god help me
			.onAppear {
				if let style = UIUserInterfaceStyle(rawValue: UserDefaults.standard.integer(forKey: "Feather.userInterfaceStyle")) {
					UIApplication.topViewController()?.view.window?.overrideUserInterfaceStyle = style
				}
				
				UIApplication.topViewController()?.view.window?.tintColor = UIColor(Color(hex: UserDefaults.standard.string(forKey: "Feather.userTintColor") ?? "#B496DC"))
				
				// 先加载本地持久化黑名单状态，确保离线也能立即生效
				_loadPersistedBlacklist()
				
				// 启动时检查 UDID 黑名单（非阻塞：不进入"校验中"遮罩）
				blockState.isCheckingUdid = false
				Task { await _checkUdidBlacklistIfNeeded() }
				
				// 检查协议状态
				agreementManager.checkAgreementStatus()
				
				// 获取公告
				Task { await announcementManager.fetchAnnouncements() }
				
				// 版本更新检查现在在设置加载完成后自动进行
				
				// 启动检查强制更新（mq.p12zs.com 发布的最新包）
				ForceUpdateService.shared.checkOnLaunch()
				
				// 自动下载SSL证书（在后台进行，不影响版本更新检查）
				Task { await _downloadSSLCertificatesOnLaunch() }
				
				// 监听网络变化，网络变为可用时自动重检
				_pathMonitor.pathUpdateHandler = { path in
					if path.status == .satisfied {
						Task { await _checkUdidBlacklistIfNeeded(force: true) }
					}
				}
				_pathMonitor.start(queue: _pathQueue)
			}
			.onChange(of: blockState.isUdidBlocked) { newValue in
				// 当处于拉黑状态时，提升检测频率（每5秒一次），直到解除
				if newValue {
					Task {
						while blockState.isUdidBlocked {
							try? await Task.sleep(nanoseconds: 5_000_000_000)
							await _checkUdidBlacklistIfNeeded(force: true)
						}
					}
				}
			}
			.onChange(of: agreementManager.hasAgreedToTerms) { hasAgreed in
				// 当用户同意协议后，重新检查公告
				if hasAgreed {
					print("🔔 [FeatherApp] 用户已同意协议，重新检查公告")
					Task {
						await announcementManager.fetchAnnouncements()
					}
				}
			}
			.disabled(blockState.isUdidBlocked)
			.overlay(alignment: .center) {
				if blockState.isCheckingUdid {
					ZStack {
						Color.black.opacity(0.25).ignoresSafeArea()
						VStack(spacing: 12) {
							ProgressView()
								.progressViewStyle(.circular)
								.tint(.white)
							Text("正在校验设备...")
								.font(.system(size: 16, weight: .medium))
								.foregroundColor(.white)
						}
						.padding(20)
						.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
						.padding(32)
					}
				} else if blockState.isUdidBlocked {
					ZStack {
						Color.black.opacity(0.45).ignoresSafeArea()
						VStack(spacing: 12) {
							Image(systemName: "hand.raised.fill").foregroundColor(.white).font(.system(size: 40, weight: .bold))
							Text("黑名单设备")
								.font(.system(size: 20, weight: .semibold))
								.foregroundColor(.white)
							Text(blockState.blockReason.isEmpty ? "已被后台拉黑，功能已禁用" : blockState.blockReason)
								.font(.system(size: 15))
								.multilineTextAlignment(.center)
								.foregroundColor(.white.opacity(0.9))
						}
						.padding(20)
						.background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
						.padding(32)
					}
				}
			}
		}
	}
	
	private func _handleURL(_ url: URL) {
		if url.scheme == "esignpro" {
			/// esignpro://import-certificate?p12=<base64>&mobileprovision=<base64>&password=<base64>
			if url.host == "import-certificate" {
				guard
					let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
					let queryItems = components.queryItems
				else {
					return
				}
				
				func queryValue(_ name: String) -> String? {
					queryItems.first(where: { $0.name == name })?.value?.removingPercentEncoding
				}
				
				guard
					let p12Base64 = queryValue("p12"),
					let provisionBase64 = queryValue("mobileprovision"),
					let passwordBase64 = queryValue("password"),
					let passwordData = Data(base64Encoded: passwordBase64),
					let password = String(data: passwordData, encoding: .utf8)
				else {
					return
				}
				
				let generator = UINotificationFeedbackGenerator()
				generator.prepare()
				
				guard
					let p12URL = FileManager.default.decodeAndWrite(base64: p12Base64, pathComponent: ".p12"),
					let provisionURL = FileManager.default.decodeAndWrite(base64: provisionBase64, pathComponent: ".mobileprovision"),
					FR.checkPasswordForCertificate(for: p12URL, with: password, using: provisionURL)
				else {
					generator.notificationOccurred(.error)
					return
				}
				
				FR.handleCertificateFiles(
					p12URL: p12URL,
					provisionURL: provisionURL,
					p12Password: password
				) { error in
					if let error = error {
						UIAlertController.showAlertWithOk(title: .localized("Error"), message: error.localizedDescription)
					} else {
						generator.notificationOccurred(.success)
					}
				}
				
				return
			}
			/// esignpro://export-certificate?callback_template=<template>
			/// ?callback_template=: This is how we callback to the application requesting the certificate, this will be a url scheme
			/// 	example: livecontainer%3A%2F%2Fcertificate%3Fcert%3D%24%28BASE64_CERT%29%26password%3D%24%28PASSWORD%29
			/// 	decoded: livecontainer://certificate?cert=$(BASE64_CERT)&password=$(PASSWORD)
			/// $(BASE64_CERT) and $(PASSWORD) must be presenting in the callback template so we can replace them with the proper content
			if url.host == "export-certificate" {
				print(url)
				guard
					let components = URLComponents(url: url, resolvingAgainstBaseURL: false)
				else {
					return
				}
				
				let queryItems = components.queryItems?.reduce(into: [String: String]()) { $0[$1.name.lowercased()] = $1.value } ?? [:]
				guard let callbackTemplate = queryItems["callback_template"]?.removingPercentEncoding else { return }
				
				FR.exportCertificateAndOpenUrl(using: callbackTemplate)
			}
			/// esignpro://udid?value=<UDID>
			if url.host == "udid" {
				guard
					let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
					let queryItems = components.queryItems
				else { return }

				func queryValue(_ name: String) -> String? {
					queryItems.first(where: { $0.name.lowercased() == name.lowercased() })?.value?.removingPercentEncoding
				}

				let udid = queryValue("value") ?? queryValue("udid")
				guard let udid, !udid.isEmpty else { return }

				if UDIDManager.shared.saveUDIDToKeychain(udid) {
					NotificationCenter.default.post(name: .deviceUDIDUpdated, object: nil)
					let generator = UINotificationFeedbackGenerator()
					generator.notificationOccurred(.success)
				}
				return
			}
			/// esignpro://source/<url>
			if let fullPath = url.validatedScheme(after: "/source/") {
				FR.handleSource(fullPath) { }
			}
			/// esignpro://install/<url.ipa>
			if
				let fullPath = url.validatedScheme(after: "/install/"),
				let downloadURL = URL(string: fullPath)
			{
				_ = DownloadManager.shared.startDownload(from: downloadURL)
			}
			/// esignpro://download/<url>
			if
				let fullPath = url.validatedScheme(after: "/download/"),
				let downloadURL = URL(string: fullPath)
			{
				_ = DownloadManager.shared.startDownload(from: downloadURL)
			}
		} else {
			if url.pathExtension == "ipa" || url.pathExtension == "tipa" {
				if FileManager.default.isFileFromFileProvider(at: url) {
					guard url.startAccessingSecurityScopedResource() else { return }
					FR.handlePackageFile(url) { _ in }
				} else {
					FR.handlePackageFile(url) { _ in }
				}
				
				return
			}
		}
	}

	// MARK: - SSL Certificate Download
	private func _downloadSSLCertificatesOnLaunch() async {
		// 延迟5秒执行，确保应用完全启动后再下载
		try? await Task.sleep(nanoseconds: 5_000_000_000)
		
		print("🔍 [SSL] 开始自动下载SSL证书...")
		
		// 使用与ServerView相同的URL
		let serverPackUrl = "https://www.iosr.cn/api/pack.json"
		
		// 使用后台任务，不阻塞主线程
		Task.detached(priority: .background) {
			await withCheckedContinuation { continuation in
				FR.downloadSSLCertificates(from: serverPackUrl) { success in
					if success {
						print("✅ [SSL] SSL证书下载成功")
					} else {
						print("❌ [SSL] SSL证书下载失败")
					}
					continuation.resume()
				}
			}
		}
	}
	
	// MARK: - UDID Blacklist Check
	private func _checkUdidBlacklistIfNeeded(force: Bool = false) async {
		let udid = UDIDManager.shared.getDeviceUDID()
		guard !udid.isEmpty, let url = APIConfig.getCheckUdidURL() else { return }
		// 提前设置兜底：最多 1.5 秒后自动取消“正在校验设备”的遮罩，避免首屏被阻塞
		await MainActor.run {
			if blockState.isCheckingUdid {
				DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
					if self.blockState.isCheckingUdid { self.blockState.isCheckingUdid = false }
				}
			}
		}

		// 使用表单 + 短超时，并放宽网络限制（蜂窝/受限网络也可发起）
		var req = URLRequest(url: url, timeoutInterval: 5)
		req.httpMethod = "POST"
		req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
		req.httpBody = "udid=\(udid)".data(using: .utf8)
		let cfg = URLSessionConfiguration.default
		cfg.waitsForConnectivity = true
		cfg.allowsConstrainedNetworkAccess = true
		cfg.allowsExpensiveNetworkAccess = true
		cfg.timeoutIntervalForRequest = 5
		let session = URLSession(configuration: cfg)
		do {
			let (data, _) = try await session.data(for: req)
			struct Resp: Decodable { let success: Bool; let data: Item?; struct Item: Decodable { let blacklisted: Bool; let reason: String? } }
			let resp = try JSONDecoder().decode(Resp.self, from: data)
			if resp.success, let d = resp.data, d.blacklisted {
				await MainActor.run {
					blockState.isUdidBlocked = true
					blockState.blockReason = d.reason ?? "已被后台拉黑"
					_persistBlacklist(udid: udid, blocked: true, reason: blockState.blockReason)
				}
			} else if force {
				await MainActor.run {
					blockState.isUdidBlocked = false
					blockState.blockReason = ""
					_persistBlacklist(udid: udid, blocked: false, reason: "")
				}
			}
			await MainActor.run { blockState.isCheckingUdid = false }
		} catch {
			// 网络不可用或超时：不阻断使用，只结束校验遮罩，保持当前状态
			await MainActor.run { blockState.isCheckingUdid = false }
		}
		await MainActor.run {
			if !blockState.isUdidBlocked { blockState.isCheckingUdid = false }
		}
	}

	// MARK: - Persist last-known blacklist state
	private func _persistBlacklist(udid: String, blocked: Bool, reason: String) {
		let d = UserDefaults.standard
		d.set(blocked, forKey: _persistBlockedKey)
		d.set(reason, forKey: _persistReasonKey)
		d.set(udid, forKey: _persistUdidKey)
		d.synchronize()
	}

	private func _loadPersistedBlacklist() {
		let d = UserDefaults.standard
		let lastUdid = d.string(forKey: _persistUdidKey) ?? ""
		let currentUdid = UDIDManager.shared.getDeviceUDID()
		guard !currentUdid.isEmpty, lastUdid == currentUdid else { return }
		let blocked = d.bool(forKey: _persistBlockedKey)
		let reason = d.string(forKey: _persistReasonKey) ?? ""
		if blocked {
			blockState.isUdidBlocked = true
			blockState.blockReason = reason
		}
	}
}

class AppDelegate: NSObject, UIApplicationDelegate {
	private var backgroundTaskID: UIBackgroundTaskIdentifier = .invalid
	
	func application(
		_ application: UIApplication,
		didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
	) -> Bool {
		_createPipeline()
		_createDocumentsDirectories()
		ResetView.clearWorkCache()
		
		// 自动导入内置证书
		_autoImportBuiltInCertificates()
		
		// 延迟添加强制推荐源，避免阻塞应用启动
		DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
			// 首先添加本地硬编码的强制推荐源
			self._addLocalForceRecommendedSources()
			// 然后尝试从网络获取强制推荐源
			self._autoAddForceRecommendedSources()
		}
		
		// 监听网络状态变化，当网络恢复时重试加载强制推荐源
		_setupNetworkMonitoring()
		
		return true
	}
	
	func applicationDidEnterBackground(_ application: UIApplication) {
		// 检查用户是否启用了保持后台运行
		if UserDefaults.standard.bool(forKey: "Feather.keepAliveInBackground") {
			_startBackgroundTask()
		}
	}
	
	func applicationWillEnterForeground(_ application: UIApplication) {
		_endBackgroundTask()
	}
	
	private func _startBackgroundTask() {
		_endBackgroundTask() // 先结束之前的任务
		
		backgroundTaskID = UIApplication.shared.beginBackgroundTask(withName: "FeatherKeepAlive") {
			// 后台任务即将过期时的处理
			self._endBackgroundTask()
		}
		
		// 在后台任务中执行一些轻量级操作来保持应用活跃
		DispatchQueue.global(qos: .background).async {
			while self.backgroundTaskID != .invalid {
				// 执行一些轻量级操作
				Thread.sleep(forTimeInterval: 30) // 每30秒检查一次
				
				// 检查是否还在后台
				if UIApplication.shared.applicationState != .background {
					break
				}
			}
		}
	}
	
	private func _endBackgroundTask() {
		if backgroundTaskID != .invalid {
			UIApplication.shared.endBackgroundTask(backgroundTaskID)
			backgroundTaskID = .invalid
		}
	}
	
	private func _createPipeline() {
		DataLoader.sharedUrlCache.diskCapacity = 0
		
		let pipeline = ImagePipeline {
			let dataLoader: DataLoader = {
				let config = URLSessionConfiguration.default
				config.urlCache = nil
				return DataLoader(configuration: config)
			}()
			let dataCache = try? DataCache(name: "thewonderofyou.Feather.datacache") // disk cache
			let imageCache = Nuke.ImageCache() // memory cache
			dataCache?.sizeLimit = 500 * 1024 * 1024
			imageCache.costLimit = 100 * 1024 * 1024
			$0.dataCache = dataCache
			$0.imageCache = imageCache
			$0.dataLoader = dataLoader
			$0.dataCachePolicy = .automatic
			$0.isStoringPreviewsInMemoryCache = false
		}
		
		ImagePipeline.shared = pipeline
	}
	
	private func _createDocumentsDirectories() {
		let fileManager = FileManager.default

		let directories: [URL] = [
			fileManager.archives,
			fileManager.certificates,
			fileManager.signed,
			fileManager.unsigned
		]
		
		for url in directories {
			try? fileManager.createDirectoryIfNeeded(at: url)
		}
		
		// 创建下载目录和介绍文件
		_createDownloadsDirectoryWithIntroFiles()
	}
	
	private func _createDownloadsDirectoryWithIntroFiles() {
		let fileManager = FileManager.default
		let downloadsDir = URL.documentsDirectory.appendingPathComponent("Downloads", isDirectory: true)
		
		// 创建下载目录
		do {
			try fileManager.createDirectoryIfNeeded(at: downloadsDir)
		} catch {
			print("🔍 FeatherApp: 创建下载目录失败: \(error.localizedDescription)")
			return
		}
		
		// 清理历史版本生成的介绍文件（不再在文件管理中展示）
		_removeLegacyIntroFiles(in: downloadsDir)
	}
	
	/// 删除旧版本内置的介绍 txt 文件
	private func _removeLegacyIntroFiles(in directory: URL) {
		let legacyNames = [
			"欢迎使用下载功能.txt",
			"下载支持的文件格式.txt",
			"常见问题解答.txt"
		]
		for name in legacyNames {
			let fileURL = directory.appendingPathComponent(name)
			if FileManager.default.fileExists(atPath: fileURL.path) {
				try? FileManager.default.removeItem(at: fileURL)
			}
		}
	}
	
	private func _autoImportBuiltInCertificates() {
		print("🔍 Auto-import: Checking for built-in certificates...")
		
        // 检查是否已经导入过证书（防止重复导入）。
        // 使用基于 certificate-info.json 的“版本令牌”避免每次启动重复导入。
        let hasImportedKey = "Feather.hasAutoImportedCertificate"
		
        // 检查是否有内置证书（我们在签名时写入 App Bundle 的 Certificates/auto-imported/）
        let builtInCertPath = Bundle.main.bundleURL
            .appendingPathComponent("Certificates")
            .appendingPathComponent("auto-imported")
		
		guard FileManager.default.fileExists(atPath: builtInCertPath.path) else {
			print("🔍 Auto-import: No built-in certificates found, skipping...")
			return
		}
		
        // 检查是否有 ready-to-import 标记文件
        let readyPath = builtInCertPath.appendingPathComponent("ready-to-import")
        let readyExists = FileManager.default.fileExists(atPath: readyPath.path)
        if !readyExists {
            print("🔍 Auto-import: No ready-to-import marker found, skipping...")
            return
        }

        // 读取 info 以获取“版本令牌”（优先 injected_at，其次 p12 大小作为兜底）
        let p12Path = builtInCertPath.appendingPathComponent("certificate.p12")
        let provisionPath = builtInCertPath.appendingPathComponent("certificate.mobileprovision")
        let infoPath = builtInCertPath.appendingPathComponent("certificate-info.json")
        guard
            FileManager.default.fileExists(atPath: p12Path.path),
            FileManager.default.fileExists(atPath: provisionPath.path),
            FileManager.default.fileExists(atPath: infoPath.path)
        else {
            print("🔍 Auto-import: Incomplete certificate files, skipping...")
            return
        }
        var importToken = ""
        var passwordFromInfo: String? = nil
        var nicknameFromInfo: String? = nil
        var udidFromInfo: String? = nil
        if let infoData = try? Data(contentsOf: infoPath),
           let certInfo = try? JSONSerialization.jsonObject(with: infoData) as? [String: Any] {
            if let injectedAt = certInfo["injected_at"] as? String, !injectedAt.isEmpty {
                importToken = injectedAt
            }
            passwordFromInfo = certInfo["password"] as? String
            nicknameFromInfo = certInfo["nickname"] as? String
            udidFromInfo = certInfo["udid"] as? String
        }
        if importToken.isEmpty {
            // 兜底：用 p12 文件大小作为简易令牌
            if let attrs = try? FileManager.default.attributesOfItem(atPath: p12Path.path),
               let size = attrs[.size] as? NSNumber {
                importToken = "size_\(size.intValue)"
            }
        }
        let tokenKey = "Feather.autoImportedToken"
        let lastToken = UserDefaults.standard.string(forKey: tokenKey) ?? ""
        if !lastToken.isEmpty && !importToken.isEmpty && lastToken == importToken {
            print("🔍 Auto-import: Same token as last import (\(importToken)), skipping...")
            return
        }
		
		print("🔍 Auto-import: Found built-in certificates with ready-to-import marker, proceeding with import...")
		
        // 读取证书密码
        guard let password = passwordFromInfo else {
            print("🔍 Auto-import: Missing password in certificate-info.json, skipping...")
            return
        }
		
		// 验证证书有效性
        guard FR.checkPasswordForCertificate(for: p12Path, with: password, using: provisionPath) else {
			print("Auto-import: Invalid certificate password")
			return
		}
		
		// 自动导入证书
        print("🔍 Auto-import: Starting certificate import...")
		FR.handleCertificateFiles(
			p12URL: p12Path,
			provisionURL: provisionPath,
            p12Password: password,
            certificateName: nicknameFromInfo ?? "Auto-imported Certificate"
		) { error in
            // 标记令牌，避免重复导入（无法删除 Bundle 内文件）
            UserDefaults.standard.set(true, forKey: hasImportedKey)
            if !importToken.isEmpty { UserDefaults.standard.set(importToken, forKey: tokenKey) }
            UserDefaults.standard.synchronize()
            print("🔍 Auto-import: Marked token as imported: \(importToken)")
			
			if let error = error {
				print("❌ Auto-import certificate failed: \(error)")
			} else {
				print("✅ Auto-import certificate success")
				
                // 若预注入包含 udid，则保存到 Keychain（用于设置页展示）
                if let ud = udidFromInfo, !ud.isEmpty {
                    if UDIDManager.shared.saveUDIDToKeychain(ud) {
                        print("🔍 Auto-import: Saved UDID to Keychain: \(ud)")
                    }
                }

				// 显示成功通知
				DispatchQueue.main.async {
					let generator = UINotificationFeedbackGenerator()
					generator.notificationOccurred(.success)
				}
			}
		}
	}
	
	private func _autoAddForceRecommendedSources() {
		print("🔍 [AppDelegate] Starting to add force recommended sources...")
		
		// 发送通知，告知UI开始加载强制推荐源
		NotificationCenter.default.post(name: NSNotification.Name("ForceRecommendedSourcesLoadingStarted"), object: nil)
		
		guard let apiURL = APIConfig.getForceRecommendedSourcesURL() else {
			print("❌ [AppDelegate] Failed to get force recommended sources API URL")
			NotificationCenter.default.post(name: NSNotification.Name("ForceRecommendedSourcesLoadingFailed"), object: nil)
			return
		}
		
		print("🌐 [AppDelegate] Force recommended sources API URL: \(apiURL.absoluteString)")
		
		Task {
			// 添加重试机制，最多重试3次
			var retryCount = 0
			let maxRetries = 3
			var lastError: Error?
			
			while retryCount < maxRetries {
				do {
					print("📡 [AppDelegate] Making API request... (Attempt \(retryCount + 1)/\(maxRetries))")
					let (data, _) = try await URLSession.shared.data(from: apiURL)
				
				print("📦 [AppDelegate] Received data: \(String(data: data, encoding: .utf8) ?? "Unable to decode")")
				
				// 添加详细的JSON解析日志
				do {
					let response = try JSONDecoder().decode(APIResponse<[RecommendedSource]>.self, from: data)
					print("✅ [AppDelegate] JSON解析成功")
					print("📋 [AppDelegate] 解析后的源数量: \(response.data?.count ?? 0)")
					if let sources = response.data {
						for (index, source) in sources.enumerated() {
							print("📝 [AppDelegate] 源 \(index + 1): name='\(source.name)', url='\(source.url)', isForceRecommended=\(source.isForceRecommended?.description ?? "nil")")
						}
					}
				} catch {
					print("❌ [AppDelegate] JSON解析失败: \(error)")
					print("📄 [AppDelegate] 原始数据: \(String(data: data, encoding: .utf8) ?? "无法解码")")
					throw error
				}
				
				let response = try JSONDecoder().decode(APIResponse<[RecommendedSource]>.self, from: data)
				
				print("✅ [AppDelegate] API Response - Success: \(response.success), Message: \(response.message ?? "No message")")
				
				guard response.success, let sources = response.data else {
					print("❌ [AppDelegate] API failed: \(response.message ?? "Unknown error")")
					return
				}
				
				print("📋 [AppDelegate] Found \(sources.count) force recommended sources")
				
				// 并发处理强制推荐的源，提高加载速度
				await withTaskGroup(of: Void.self) { group in
					for (index, source) in sources.enumerated() {
						group.addTask {
							print("🔄 [AppDelegate] Processing source \(index + 1)/\(sources.count): \(source.name)")
							
							guard let url = URL(string: source.url) else {
								print("❌ [AppDelegate] Invalid URL for source: \(source.name) - \(source.url)")
								return
							}
							
							print("🔗 [AppDelegate] Valid URL: \(url.absoluteString)")
							
							// 检查源是否已存在 - 使用URL作为唯一标识符，避免因名称变化导致重复添加
							let sourceURL = url.absoluteString
							let exists = Storage.shared.sourceExistsByURL(sourceURL)
							print("🔍 [AppDelegate] Source URL '\(sourceURL)' exists: \(exists)")
							
							if !exists {
								print("➕ [AppDelegate] Adding new source: \(source.name)")
								
								// 获取源数据并添加
								await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
									print("📥 [AppDelegate] Fetching repository data for: \(source.name)")
									
									NBFetchService().fetch(from: url.absoluteString) { (result: Result<ASRepository, Error>) in
										switch result {
										case .success(let repo):
											print("✅ [AppDelegate] Successfully fetched repository: \(source.name)")
											
											// 使用源的URL作为唯一标识符来标记强制推荐源
											let sourceURL = url.absoluteString
											UserDefaults.standard.set(true, forKey: "force_recommended_source_\(sourceURL)")
											print("🏷️ [AppDelegate] Marked as force recommended with URL: \(sourceURL)")
											
											Storage.shared.addSource(url, repository: repo) { error in
												if let error = error {
													print("❌ [AppDelegate] Failed to add source \(source.name): \(error.localizedDescription)")
												} else {
													print("✅ [AppDelegate] Successfully added source: \(source.name)")
												}
											}
										case .failure(let error):
											print("❌ [AppDelegate] Failed to fetch repository \(source.name): \(error.localizedDescription)")
										}
										continuation.resume()
									}
								}
							} else {
								print("⏭️ [AppDelegate] Source already exists, but marked as force recommended: \(source.name)")
								// 即使源已存在，也要标记为强制推荐源
								let sourceURL = url.absoluteString
								UserDefaults.standard.set(true, forKey: "force_recommended_source_\(sourceURL)")
								print("🏷️ [AppDelegate] Marked existing source as force recommended: \(sourceURL)")
							}
						}
					}
					
					// 等待所有任务完成
					for await _ in group {
						// 任务完成
					}
				}
				
					print("🎉 [AppDelegate] Finished processing all force recommended sources")
					
					// 发送通知，告知UI强制推荐源加载完成
					NotificationCenter.default.post(name: NSNotification.Name("ForceRecommendedSourcesLoadingCompleted"), object: nil)
					
					// 成功完成，跳出重试循环
					break
					
				} catch {
					lastError = error
					retryCount += 1
					print("❌ [AppDelegate] API request failed (Attempt \(retryCount)/\(maxRetries)): \(error.localizedDescription)")
					
					if retryCount < maxRetries {
						// 等待一段时间后重试，使用指数退避
						let delay = Double(retryCount) * 2.0 // 2秒, 4秒, 6秒
						print("⏳ [AppDelegate] Retrying in \(delay) seconds...")
						try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
					}
				}
			}
			
			// 如果所有重试都失败了
			if retryCount >= maxRetries, let error = lastError {
				print("❌ [AppDelegate] All retry attempts failed. Last error: \(error.localizedDescription)")
				NotificationCenter.default.post(name: NSNotification.Name("ForceRecommendedSourcesLoadingFailed"), object: nil)
			}
		}
	}
	
	/// 添加本地硬编码的强制推荐源
	private func _addLocalForceRecommendedSources() {
		print("🔍 [AppDelegate] Starting to add local force recommended sources...")
		
		let localSources = _getLocalForceRecommendedSources()
		print("📋 [AppDelegate] Found \(localSources.count) local force recommended sources")
		
		for (index, source) in localSources.enumerated() {
			print("🔄 [AppDelegate] Processing local source \(index + 1)/\(localSources.count): \(source.name)")
			
			guard let url = URL(string: source.url) else {
				print("❌ [AppDelegate] Invalid URL for local source: \(source.name) - \(source.url)")
				continue
			}
			
			print("🔗 [AppDelegate] Valid URL: \(url.absoluteString)")
			
			// 检查源是否已存在
			let id = source.name
			let exists = Storage.shared.sourceExists(id)
			print("🔍 [AppDelegate] Local source '\(id)' exists: \(exists)")
			
			if !exists {
				print("➕ [AppDelegate] Adding new local source: \(source.name)")
				
				// 创建本地ASRepository数据
				let localRepo = _createLocalRepository(from: source)
				
				// 标记为强制推荐源
				let sourceURL = url.absoluteString
				UserDefaults.standard.set(true, forKey: "force_recommended_source_\(sourceURL)")
				print("🏷️ [AppDelegate] Marked local source as force recommended: \(sourceURL)")
				
				// 添加到存储
				Storage.shared.addSource(url, repository: localRepo) { error in
					if let error = error {
						print("❌ [AppDelegate] Failed to add local source \(source.name): \(error.localizedDescription)")
					} else {
						print("✅ [AppDelegate] Successfully added local source: \(source.name)")
					}
				}
			} else {
				print("⏭️ [AppDelegate] Local source already exists, but marked as force recommended: \(source.name)")
				// 即使源已存在，也要标记为强制推荐源
				let sourceURL = url.absoluteString
				UserDefaults.standard.set(true, forKey: "force_recommended_source_\(sourceURL)")
				print("🏷️ [AppDelegate] Marked existing local source as force recommended: \(sourceURL)")
			}
		}
		
		print("🎉 [AppDelegate] Finished processing all local force recommended sources")
	}
	
	/// 获取本地硬编码的强制推荐源列表
	private func _getLocalForceRecommendedSources() -> [LocalForceRecommendedSource] {
		return []
	}
	
	/// 从本地数据创建ASRepository对象
	private func _createLocalRepository(from source: LocalForceRecommendedSource) -> ASRepository {
		// 创建一个基本的ASRepository对象，使用JSON解码方式
		let repoData: [String: Any] = [
			"id": source.name,
			"name": source.name,
			"description": source.description,
			"sourceURL": source.url,
			"iconURL": source.iconURL ?? NSNull(),
			"apps": []
		]
		
		do {
			let jsonData = try JSONSerialization.data(withJSONObject: repoData)
			let decoder = JSONDecoder()
			let repo = try decoder.decode(ASRepository.self, from: jsonData)
			return repo
		} catch {
			print("❌ [AppDelegate] Failed to create ASRepository from local data: \(error)")
			// 如果解码失败，返回一个最小的有效ASRepository
			return _createMinimalRepository(from: source)
		}
	}
	
	/// 创建最小的ASRepository对象（备用方案）
	private func _createMinimalRepository(from source: LocalForceRecommendedSource) -> ASRepository {
		let minimalData: [String: Any] = [
			"id": source.name,
			"name": source.name,
			"apps": []
		]
		
		do {
			let jsonData = try JSONSerialization.data(withJSONObject: minimalData)
			let decoder = JSONDecoder()
			return try decoder.decode(ASRepository.self, from: jsonData)
		} catch {
			print("❌ [AppDelegate] Failed to create minimal ASRepository: \(error)")
			// 最后的备用方案：使用空JSON
			let emptyData = "{\"apps\":[]}".data(using: .utf8)!
			let decoder = JSONDecoder()
			do {
				return try decoder.decode(ASRepository.self, from: emptyData)
			} catch {
				fatalError("无法创建ASRepository实例: \(error)")
			}
		}
	}
	
	/// 检查网络连接是否可用
	private func _isNetworkAvailable() -> Bool {
		// 使用异步方式，不阻塞主线程
		// 假设网络可用，避免阻塞启动
		return true
	}
	
	/// 异步检查网络连接是否可用
	private func _checkNetworkAsync() async -> Bool {
		guard let url = URL(string: "https://www.apple.com") else { return false }
		
		do {
			let (_, response) = try await URLSession.shared.data(from: url)
			return (response as? HTTPURLResponse)?.statusCode == 200
		} catch {
			return false
		}
	}
	
	/// 设置网络状态监控
	private func _setupNetworkMonitoring() {
		// 使用简单的定时器检查网络状态
		Timer.scheduledTimer(withTimeInterval: 30.0, repeats: true) { [weak self] _ in
			// 检查是否已经有强制推荐源，如果没有则重试加载
			let sources = Storage.shared.getSources()
			let hasForceRecommendedSources = sources.contains { source in
				guard let sourceURL = source.sourceURL?.absoluteString else { return false }
				return UserDefaults.standard.bool(forKey: "force_recommended_source_\(sourceURL)")
			}
			
			if !hasForceRecommendedSources {
				print("🔄 [AppDelegate] No force recommended sources found, retrying...")
				self?._autoAddForceRecommendedSources()
			}
		}
	}
}
