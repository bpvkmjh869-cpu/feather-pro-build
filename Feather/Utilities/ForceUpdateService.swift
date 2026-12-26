// ForceUpdateService.swift
// Feather
// 强制更新：启动检查 → 后台静默下载 → 导入 → 用本机证书签名 → 交给系统安装
// UI 只显示进度条与一行状态，不暴露签名日志，不提供跳过入口

import Foundation
import SwiftUI
import CoreData
import UIKit
import IDeviceSwift

// MARK: - 下载代理（带进度）

private final class UpdateDownloadDelegate: NSObject, URLSessionDownloadDelegate {
	private let onProgress: (Double) -> Void
	private let onFinish: (URL?, Error?) -> Void
	private var finished = false

	init(onProgress: @escaping (Double) -> Void, onFinish: @escaping (URL?, Error?) -> Void) {
		self.onProgress = onProgress
		self.onFinish = onFinish
	}

	func urlSession(
		_ session: URLSession,
		downloadTask: URLSessionDownloadTask,
		didWriteData bytesWritten: Int64,
		totalBytesWritten: Int64,
		totalBytesExpectedToWrite: Int64
	) {
		guard totalBytesExpectedToWrite > 0 else { return }
		let value = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
		onProgress(min(max(value, 0), 1))
	}

	func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
		let dest = FileManager.default.temporaryDirectory
			.appendingPathComponent("mq_force_update_\(UUID().uuidString).ipa")
		try? FileManager.default.removeItem(at: dest)
		do {
			try FileManager.default.moveItem(at: location, to: dest)
			finish(dest, nil)
		} catch {
			finish(nil, error)
		}
	}

	func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
		if let error = error {
			finish(nil, error)
		}
	}

	private func finish(_ url: URL?, _ error: Error?) {
		guard !finished else { return }
		finished = true
		onFinish(url, error)
	}
}

// MARK: - 服务

@MainActor
final class ForceUpdateService: ObservableObject {
	static let shared = ForceUpdateService()

	@Published var isPresented = false
	@Published var statusText = "正在检查更新…"
	@Published var progress: Double = 0
	@Published var failedMessage: String?
	@Published var releaseNote = ""

	private var isRunning = false
	private var serverInstaller: ServerInstaller?
	private var installerViewModel: InstallerStatusViewModel?
	private var downloadSession: URLSession?
	private var currentTask: Task<Void, Never>?

	private var currentBuild: Int {
		Int(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0") ?? 0
	}

	private var currentVersion: String {
		Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
	}

	// MARK: - 对外入口

	func checkOnLaunch() {
		guard !isRunning else { return }
		currentTask = Task { await _run() }
	}

	func retry() {
		guard !isRunning else { return }
		currentTask?.cancel()
		currentTask = Task { await _run() }
	}

	// MARK: - 主流程

	private func _run() async {
		isRunning = true
		defer { isRunning = false }

		failedMessage = nil
		progress = 0
		statusText = "正在检查更新…"

		// 1. 取服务器版本
		guard let info = await _fetchVersionInfo() else {
			// 网络异常不阻塞启动
			isPresented = false
			return
		}
		guard let serverBuild = info.build, serverBuild > currentBuild else {
			isPresented = false
			return
		}

		// 2. 有新版本，进入不可关闭的强制更新
		isPresented = true
		releaseNote = info.note ?? ""

		guard let ipaURL = info.ipaURL else {
			failedMessage = "服务器未提供更新包地址"
			return
		}

		do {
			statusText = "正在下载更新包…"
			let localIPA = try await _download(ipaURL)
			progress = 0.60

			statusText = "正在准备安装包…"
			try await _importPackage(localIPA)
			progress = 0.70

			statusText = "正在签名…"
			guard let signed = try await _signLatestImport() else {
				failedMessage = "签名失败，请确认已导入可用证书"
				return
			}
			progress = 0.90

			statusText = "正在安装…"
			try await _install(signed)
			progress = 1.0
			statusText = "请在系统弹窗中点按“安装”完成更新"
		} catch {
			failedMessage = error.localizedDescription
		}
	}

	// MARK: - 网络

	private struct VersionInfo {
		let build: Int?
		let version: String?
		let note: String?
		let ipaURL: URL?
	}

	private func _fetchVersionInfo() async -> VersionInfo? {
		guard let url = URL(string: APIConfig.appVersionInfo) else { return nil }
		var request = URLRequest(url: url)
		request.timeoutInterval = 20
		request.cachePolicy = .reloadIgnoringLocalCacheData
		request.setValue("秒签/\(currentVersion)(\(currentBuild))", forHTTPHeaderField: "User-Agent")

		guard let (data, _) = try? await URLSession.shared.data(for: request),
			  let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
			  (root["ok"] as? Bool) == true else {
			return nil
		}

		var build: Int?
		if let number = root["build"] as? Int {
			build = number
		} else if let text = root["build"] as? String {
			build = Int(text.trimmingCharacters(in: .whitespaces))
		} else if let number = root["build"] as? NSNumber {
			build = number.intValue
		}

		var ipa: URL?
		for key in ["ipa_url", "ipaUrl", "download_url"] {
			if let text = root[key] as? String, !text.isEmpty, let url = URL(string: text) {
				ipa = url
				break
			}
		}

		return VersionInfo(
			build: build,
			version: root["version"] as? String,
			note: root["note"] as? String,
			ipaURL: ipa
		)
	}

	private func _download(_ url: URL) async throws -> URL {
		try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<URL, Error>) in
			var request = URLRequest(url: url)
			request.timeoutInterval = 600
			request.setValue("秒签/\(currentVersion)(\(currentBuild))", forHTTPHeaderField: "User-Agent")

			let delegate = UpdateDownloadDelegate(
				onProgress: { [weak self] value in
					Task { @MainActor in
						self?.progress = value * 0.55
					}
				},
				onFinish: { fileURL, error in
					if let fileURL = fileURL {
						continuation.resume(returning: fileURL)
					} else {
						continuation.resume(throwing: error ?? NSError(
							domain: "ForceUpdate",
							code: -1,
							userInfo: [NSLocalizedDescriptionKey: "更新包下载失败"]
						))
					}
				}
			)

			let queue = OperationQueue()
			queue.maxConcurrentOperationCount = 1
			let session = URLSession(configuration: .default, delegate: delegate, delegateQueue: queue)
			self.downloadSession = session
			session.downloadTask(with: request).resume()
		}
	}

	// MARK: - 导入 / 签名 / 安装

	private func _importPackage(_ ipa: URL) async throws {
		try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
			FR.handlePackageFile(ipa) { error in
				if let error = error {
					continuation.resume(throwing: error)
				} else {
					continuation.resume(returning: ())
				}
			}
		}
		try? FileManager.default.removeItem(at: ipa)
	}

	private func _signLatestImport() async throws -> Signed? {
		let ctx = Storage.shared.context
		let request = NSFetchRequest<Imported>(entityName: "Imported")
		request.sortDescriptors = [NSSortDescriptor(keyPath: \Imported.date, ascending: false)]
		request.fetchLimit = 1

		guard let target = try? ctx.fetch(request).first else { return nil }

		var options = OptionsManager.shared.options
		options.post_installAppAfterSigned = false

		let certificate = _selectedCertificate()
		let logManager = SigningLogManager.shared

		let signedUUID: String? = try await withCheckedThrowingContinuation {
			(continuation: CheckedContinuation<String?, Error>) in
			FR.signPackageFileWithLogs(
				target,
				using: options,
				icon: nil,
				certificate: certificate,
				logManager: logManager
			) { error, _, uuid in
				if let error = error {
					continuation.resume(throwing: error)
				} else {
					continuation.resume(returning: uuid)
				}
			}
		}

		guard let uuid = signedUUID else { return nil }

		let signedRequest = NSFetchRequest<Signed>(entityName: "Signed")
		signedRequest.predicate = NSPredicate(format: "uuid == %@", uuid)
		signedRequest.fetchLimit = 1
		return try? ctx.fetch(signedRequest).first
	}

	private func _selectedCertificate() -> CertificatePair? {
		let certificates = Storage.shared.getAllCertificates()
		guard !certificates.isEmpty else { return nil }
		let index = UserDefaults.standard.integer(forKey: "feather.selectedCert")
		if index >= 0 && index < certificates.count {
			return certificates[index]
		}
		return certificates.first
	}

	private func _install(_ signed: Signed) async throws {
		let viewModel = InstallerStatusViewModel(isIdevice: false)
		installerViewModel = viewModel

		let handler = ArchiveHandler(app: signed, viewModel: viewModel)
		try await handler.move()
		let packageUrl = try await handler.archive()

		// 本地安装服务使用明文 HTTP 回环，避免自签证书被系统拒绝
		if UserDefaults.standard.object(forKey: "Feather.serverMethod") == nil {
			UserDefaults.standard.set(1, forKey: "Feather.serverMethod")
		}

		let installer = try ServerInstaller(app: signed, viewModel: viewModel)
		installer.packageUrl = packageUrl
		serverInstaller = installer
		viewModel.status = .ready

		// 保持心跳，安装期间进程不被回收
		HeartbeatManager.shared.start(true)

		guard let link = URL(string: installer.iTunesLink) else {
			throw NSError(
				domain: "ForceUpdate",
				code: -2,
				userInfo: [NSLocalizedDescriptionKey: "安装链接生成失败"]
			)
		}
		_ = await UIApplication.shared.open(link)
	}
}

// MARK: - 遮罩

struct ForceUpdateOverlay: View {
	@ObservedObject private var service = ForceUpdateService.shared

	var body: some View {
		Group {
			if service.isPresented {
				ZStack {
					Color.black.opacity(0.94).ignoresSafeArea()

					VStack(spacing: 20) {
						Image(systemName: "arrow.down.circle")
							.font(.system(size: 44, weight: .semibold))
							.foregroundColor(.white)

						Text("发现新版本")
							.font(.system(size: 21, weight: .bold))
							.foregroundColor(.white)

						if !service.releaseNote.isEmpty {
							Text(service.releaseNote)
								.font(.system(size: 13))
								.foregroundColor(.white.opacity(0.7))
								.multilineTextAlignment(.center)
								.padding(.horizontal, 20)
						}

						ProgressView(value: service.progress)
							.progressViewStyle(.linear)
							.tint(.white)
							.frame(width: 230)

						Text(service.failedMessage ?? service.statusText)
							.font(.system(size: 13))
							.foregroundColor(service.failedMessage == nil ? .white.opacity(0.85) : Color.red)
							.multilineTextAlignment(.center)
							.padding(.horizontal, 24)

						if service.failedMessage != nil {
							Button {
								service.retry()
							} label: {
								Text("重试")
									.font(.system(size: 15, weight: .semibold))
									.foregroundColor(.black)
									.frame(width: 150, height: 42)
									.background(Color.white)
									.clipShape(Capsule())
							}
						}
					}
					.padding(.vertical, 32)
					.padding(.horizontal, 22)
					.background(Color(white: 0.12))
					.cornerRadius(18)
				}
			}
		}
	}
}
