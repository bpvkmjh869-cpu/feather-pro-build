//
//  InstallPreview.swift
//  Feather
//
//  Created by samara on 22.04.2025.
//

import SwiftUI
import NimbleViews
import IDeviceSwift
import Zip

enum InstallationError: Error, LocalizedError {
	case appNotFound
	
	var errorDescription: String? {
		switch self {
		case .appNotFound:
			return "应用未找到"
		}
	}
}

// MARK: - View
struct InstallPreviewView: View {
	@Environment(\.dismiss) var dismiss

	@AppStorage("Feather.useShareSheetForArchiving") private var _useShareSheet: Bool = false
	@AppStorage("Feather.installationMethod") private var _installationMethod: Int = 0
	@AppStorage("Feather.serverMethod") private var _serverMethod: Int = 1
	@State private var _didOpenInstallLink = false
	
	var app: AppInfoPresentable
	@StateObject var viewModel: InstallerStatusViewModel
	@StateObject var installer: ServerInstaller
	
	@State var isSharing: Bool
	
	init(app: AppInfoPresentable, isSharing: Bool = false) {
		self.app = app
		self.isSharing = isSharing
		// 兜底：未设置过服务器类型时显式写入 Semi Local(1)，
		// 保证界面显示、UserDefaults 取值、本地服务器生成 URL 三者完全一致。
		if UserDefaults.standard.object(forKey: "Feather.serverMethod") == nil {
			UserDefaults.standard.set(1, forKey: "Feather.serverMethod")
		}
		let viewModel = InstallerStatusViewModel(isIdevice: UserDefaults.standard.integer(forKey: "Feather.installationMethod") == 1)
		self._viewModel = StateObject(wrappedValue: viewModel)
		self._installer = StateObject(wrappedValue: try! ServerInstaller(app: app, viewModel: viewModel))
	}
	
	// MARK: Body
	var body: some View {
		ZStack {
			InstallProgressView(app: app, viewModel: viewModel)
			_status()
			_button()
		}
		.frame(maxWidth: .infinity, maxHeight: 200)
		.background(Color(UIColor.secondarySystemBackground))
		.cornerRadius(12)
		.padding()
		.onReceive(viewModel.$status) { newStatus in
			// 已签名/未签名应用统一走 itms-services 直装：
			// 不再展示内嵌 Safari 安装页，避免出现「在 iTunes 中打开此页？」这类系统询问，
			// 由系统直接弹出「安装 / 取消」按钮。
			if _installationMethod == 0, case .ready = newStatus {
				_openInstallLink()
			}
		}
		.onAppear(perform: _install)
		.onReceive(NotificationCenter.default.publisher(for: UIApplication.didEnterBackgroundNotification)) { _ in
			// 应用进入后台时，确保安装继续进行
			print("📱 [InstallPreviewView] 应用进入后台，安装继续进行")
		}
		.onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
			// 应用回到前台时，检查安装状态
			print("📱 [InstallPreviewView] 应用回到前台，检查安装状态")
		}
	}
	
	@ViewBuilder
	private func _status() -> some View {
		Label(viewModel.statusLabel, systemImage: viewModel.statusImage)
			.padding()
			.labelStyle(.titleAndIcon)
			.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
			.animation(.smooth, value: viewModel.statusImage)
	}
	
	@ViewBuilder
	private func _button() -> some View {
		ZStack {
			if viewModel.isCompleted {
				Button {
					UIApplication.openApp(with: app.identifier ?? "")
				} label: {
					NBButton("Open", systemImage: "", style: .text)
				}
				.padding()
				.compatTransition()
			}
		}
		.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
		.animation(.easeInOut(duration: 0.3), value: viewModel.isCompleted)
	}
	
	/// 直接调起系统安装：itms-services 链接交给系统处理，弹出原生「安装」确认
	private func _openInstallLink() {
		guard !_didOpenInstallLink else { return }
		guard let url = URL(string: installer.iTunesLink) else { return }
		_didOpenInstallLink = true
		UIApplication.shared.open(url, options: [:]) { success in
			guard !success else { return }
			DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
				_didOpenInstallLink = false
				UIAlertController.showAlertWithOk(
					title: .localized("Install"),
					message: "系统未响应安装请求，请稍后重试。"
				)
			}
		}
	}
	
	private func _install() {
		guard isSharing || app.identifier != Bundle.main.bundleIdentifier! || _installationMethod == 1 else {
			UIAlertController.showAlertWithOk(
				title: .localized("Install"),
				message: .localized("You cannot update '%@' with itself, please use an alternative tool to update it.", arguments: Bundle.main.name)
			)
			return
		}
		
		Task.detached {
			do {
				if app.isSigned {
					// 已签名应用：直接使用 .app 文件，无需额外处理
					try await _handleSignedAppInstallation()
				} else {
					// 未签名应用：使用原有的 ArchiveHandler 流程
					try await _handleUnsignedAppInstallation()
				}
			} catch {
				await MainActor.run {
					UIAlertController.showAlertWithOk(
						title: .localized("Install"),
						message: String(describing: error),
						action: {
							HeartbeatManager.shared.start(true)
							dismiss()
						}
					)
				}
			}
		}
	}
	
	private func _handleSignedAppInstallation() async throws {
		// 对于已签名应用，不使用 app.source（这个字段存储的是 IPA 路径），
		// 而是让 ArchiveHandler 去查找 .app 文件
		// 使用ArchiveHandler创建IPA文件（与原始项目一致）
		let handler = await ArchiveHandler(app: app, viewModel: viewModel)
		try await handler.move()
		
		let packageUrl = try await handler.archive()
		print("📦 InstallPreviewView: 已创建IPA文件: \(packageUrl.path)")
		
		if await !isSharing {
			if await _installationMethod == 0 {
				// iTunes 链接安装
				await MainActor.run {
					installer.packageUrl = packageUrl
					viewModel.status = .ready
				}
			} else if await _installationMethod == 1 {
				// InstallationProxy 直装
				do {
					let installHandler = await InstallationProxy(viewModel: viewModel)
					try await installHandler.install(at: packageUrl, suspend: app.identifier == Bundle.main.bundleIdentifier!)
				} catch {
					await MainActor.run {
						UIAlertController.showAlertWithOk(
							title: .localized("Install"),
							message: "InstallationProxy installation failed: \(error.localizedDescription)",
							action: { dismiss() }
						)
					}
				}
			}
		} else {
			let package = try await handler.moveToArchive(packageUrl, shouldOpen: !_useShareSheet)
			
			if !_useShareSheet {
				await MainActor.run {
					dismiss()
				}
			} else {
				if let package {
					await MainActor.run {
						dismiss()
						UIActivityViewController.show(activityItems: [package])
					}
				}
			}
		}
	}
	
	private func _handleUnsignedAppInstallation() async throws {
		let handler = await ArchiveHandler(app: app, viewModel: viewModel)
		try await handler.move()
		
		let packageUrl = try await handler.archive()
		
		if await !isSharing {
			if await _installationMethod == 0 {
				await MainActor.run {
					installer.packageUrl = packageUrl
					viewModel.status = .ready
				}
			} else if await _installationMethod == 1 {
				let handler = await InstallationProxy(viewModel: viewModel)
				try await handler.install(at: packageUrl, suspend: app.identifier == Bundle.main.bundleIdentifier!)
			}
		} else {
			let package = try await handler.moveToArchive(packageUrl, shouldOpen: !_useShareSheet)
			
			if await !_useShareSheet {
				await MainActor.run {
					dismiss()
				}
			} else {
				if let package {
					await MainActor.run {
						dismiss()
						UIActivityViewController.show(activityItems: [package])
					}
				}
			}
		}
	}
}
