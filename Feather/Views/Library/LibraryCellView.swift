//
//  LibraryAppIconView.swift
//  Feather
//
//  Created by samara on 11.04.2025.
//

import SwiftUI
import NimbleExtensions
import NimbleViews
import IDeviceSwift

// 全局服务器管理器，用于保持服务器运行
class GlobalServerManager {
	static let shared = GlobalServerManager()
	private var currentInstaller: ServerInstaller?
	private var serverTimer: Timer?
	private var activeInstallations: Set<String> = []
	
	private init() {}
	
	func startInstallation(for app: AppInfoPresentable) -> String? {
		print("🚀 GlobalServerManager: 开始安装 \(app.name ?? "未知应用")")
		
		// 如果已经有服务器在运行，直接使用现有的
		if let installer = currentInstaller {
			print("✅ GlobalServerManager: 使用现有服务器")
			activeInstallations.insert(app.uuid ?? UUID().uuidString)
			
			// 延长服务器运行时间
			serverTimer?.invalidate()
			serverTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: false) { _ in
				print("⏰ GlobalServerManager: 15秒后自动关闭服务器")
				self.stopCurrentServer()
			}
			
			return installer.iTunesLink
		}
		
		// 创建新的安装器
		let viewModel = InstallerStatusViewModel(isIdevice: false)
		do {
			let installer = try ServerInstaller(app: app, viewModel: viewModel)
			currentInstaller = installer
			activeInstallations.insert(app.uuid ?? UUID().uuidString)
			
			print("✅ GlobalServerManager: 服务器启动成功")
			
			// 取消之前的定时器
			serverTimer?.invalidate()
			
			// 15秒后自动关闭服务器（给iOS系统更多时间处理）
			serverTimer = Timer.scheduledTimer(withTimeInterval: 15.0, repeats: false) { _ in
				print("⏰ GlobalServerManager: 15秒后自动关闭服务器")
				self.stopCurrentServer()
			}
			
			return installer.iTunesLink
		} catch {
			print("❌ GlobalServerManager: 创建ServerInstaller失败: \(error)")
			return nil
		}
	}
	
	// 立即关闭服务器（当用户取消安装或弹窗消失时调用）
	func closeServerImmediately() {
		print("🛑 GlobalServerManager: 立即关闭服务器")
		stopCurrentServer()
	}
	
	private func stopCurrentServer() {
		print("🛑 GlobalServerManager: 停止当前服务器")
		serverTimer?.invalidate()
		serverTimer = nil
		currentInstaller = nil
		activeInstallations.removeAll()
	}
	
	// 手动停止服务器（用于测试）
	func forceStopServer() {
		print("🛑 GlobalServerManager: 强制停止服务器")
		stopCurrentServer()
	}
}

// MARK: - View
struct LibraryCellView: View {
	@Environment(\.horizontalSizeClass) private var horizontalSizeClass
	@Environment(\.editMode) private var editMode

	var certInfo: Date.ExpirationInfo? {
		Storage.shared.getCertificate(from: app)?.expiration?.expirationInfo()
	}
	
	var certRevoked: Bool {
		Storage.shared.getCertificate(from: app)?.revoked == true
	}
	
	var app: AppInfoPresentable
	@Binding var selectedInfoAppPresenting: AnyApp?
	@Binding var selectedSigningAppPresenting: AnyApp?
	@Binding var selectedInstallAppPresenting: AnyApp?
	@Binding var selectedAppUUIDs: Set<String>
	
	// MARK: Selections
	private var _isSelected: Bool {
		guard let uuid = app.uuid else { return false }
		return selectedAppUUIDs.contains(uuid)
	}
	
	private func _toggleSelection() {
		guard let uuid = app.uuid else { return }
		if selectedAppUUIDs.contains(uuid) {
			selectedAppUUIDs.remove(uuid)
		} else {
			selectedAppUUIDs.insert(uuid)
		}
	}
	
	// MARK: Body
	var body: some View {
		let isRegular = horizontalSizeClass != .compact
		let isEditing = editMode?.wrappedValue == .active
		
		HStack(spacing: 18) {
			if isEditing {
				Button {
					_toggleSelection()
				} label: {
					Image(systemName: _isSelected ? "checkmark.circle.fill" : "circle")
						.foregroundColor(_isSelected ? .accentColor : .secondary)
						.font(.title2)
				}
				.buttonStyle(.borderless)
			}
			
			FRAppIconView(app: app, size: 57)
			
			NBTitleWithSubtitleView(
				title: app.name ?? .localized("Unknown"),
				subtitle: _desc,
				linelimit: 0
			)
			
			if !isEditing {
				_buttonActions(for: app)
			}
		}
		.padding(isRegular ? 12 : 0)
		.background(
			isRegular
			? RoundedRectangle(cornerRadius: 18, style: .continuous)
				.fill(_isSelected && isEditing ? Color.accentColor.opacity(0.1) : Color(.quaternarySystemFill))
			: nil
		)
		.contentShape(Rectangle())
		.onTapGesture {
			if isEditing {
				_toggleSelection()
			} else {
				// 对于所有应用，点击显示操作菜单
				_showActionSheet(for: app)
			}
		}
		.contextMenu {
			if !isEditing {
				_contextActions(for: app)
				Divider()
				_contextActionsExtra(for: app)
				Divider()
				Button(.localized("Delete"), systemImage: "trash", role: .destructive) {
					print("🗑️ [LibraryCellView] 长按菜单删除按钮被点击: \(app.name ?? "Unknown")")
					Storage.shared.deleteApp(for: app)
				}
			}
		}
	}
	
	private var _desc: String {
		if let version = app.version, let id = app.identifier {
			return "\(version) • \(id)"
		} else {
			return .localized("Unknown")
		}
	}
}


// MARK: - Extension: View
extension LibraryCellView {
	@ViewBuilder
	private func _contextActions(for app: AppInfoPresentable) -> some View {
		Button(.localized("Get Info"), systemImage: "info.circle") {
			selectedInfoAppPresenting = AnyApp(base: app)
		}
	}
	
	@ViewBuilder
	private func _contextActionsExtra(for app: AppInfoPresentable) -> some View {
		if app.isSigned {
			if let id = app.identifier {
				Button(.localized("Open"), systemImage: "app.badge.checkmark") {
					UIApplication.openApp(with: id)
				}
			}
			Button(.localized("Install"), systemImage: "square.and.arrow.down") {
				selectedInstallAppPresenting = AnyApp(base: app)
			}
			Button(.localized("Re-sign"), systemImage: "signature") {
				selectedSigningAppPresenting = AnyApp(base: app)
			}
			Button(.localized("Export"), systemImage: "square.and.arrow.up") {
				selectedInstallAppPresenting = AnyApp(base: app, archive: true)
			}
			Button("分享", systemImage: "square.and.arrow.up") {
				_shareApp(app)
			}
		} else {
			Button(.localized("Install"), systemImage: "square.and.arrow.down") {
				selectedInstallAppPresenting = AnyApp(base: app)
			}
			Button(.localized("Sign"), systemImage: "signature") {
				selectedSigningAppPresenting = AnyApp(base: app)
			}
			Button("分享", systemImage: "square.and.arrow.up") {
				_shareApp(app)
			}
		}
	}
	
	@ViewBuilder
	private func _buttonActions(for app: AppInfoPresentable) -> some View {
		Group {
			if app.isSigned {
				Button {
					print("🔍 已签名应用按钮点击安装: \(app.name ?? "Unknown")")
					selectedInstallAppPresenting = AnyApp(base: app)
				} label: {
					FRExpirationPillView(
						title: .localized("Install"),
						revoked: certRevoked,
						expiration: certInfo
					)
				}
			} else {
				// 未签名应用不再显示签名按钮，通过点击显示操作菜单
				EmptyView()
			}
		}
		.buttonStyle(.borderless)
	}
	
	// MARK: - Action Sheet
	private func _showActionSheet(for app: AppInfoPresentable) {
		let alert = UIAlertController(title: app.name ?? .localized("Unknown"), message: nil, preferredStyle: .actionSheet)
		
		if app.isSigned {
			// 已签名应用的操作选项
			print("🔍 已签名应用操作菜单: \(app.name ?? "Unknown")")
			
			// 安装
			alert.addAction(UIAlertAction(title: .localized("Install"), style: .default) { _ in
				print("🔍 已签名应用点击安装: \(app.name ?? "Unknown")")
				selectedInstallAppPresenting = AnyApp(base: app)
			})
			
			// 详情
			alert.addAction(UIAlertAction(title: .localized("Details"), style: .default) { _ in
				selectedInfoAppPresenting = AnyApp(base: app)
			})
			
			// 重新签名
			alert.addAction(UIAlertAction(title: .localized("Re-sign"), style: .default) { _ in
				selectedSigningAppPresenting = AnyApp(base: app)
			})
			
			// 打包
			alert.addAction(UIAlertAction(title: .localized("Package"), style: .default) { _ in
				selectedInstallAppPresenting = AnyApp(base: app, archive: true)
			})
			
			// 分享
			alert.addAction(UIAlertAction(title: "分享", style: .default) { _ in
				_shareApp(app)
			})
			
			// 删除
			alert.addAction(UIAlertAction(title: .localized("Delete"), style: .destructive) { _ in
				print("🗑️ [LibraryCellView] 已签名应用Action Sheet删除按钮被点击: \(app.name ?? "Unknown")")
				Storage.shared.deleteApp(for: app)
			})
			
		} else {
			// 未签名应用的操作选项
			
			// 签名
			alert.addAction(UIAlertAction(title: .localized("Sign"), style: .default) { _ in
				selectedSigningAppPresenting = AnyApp(base: app)
			})
			
			// 安装
			alert.addAction(UIAlertAction(title: .localized("Install"), style: .default) { _ in
				print("🔍 未签名应用Action Sheet点击安装: \(app.name ?? "Unknown")")
				selectedInstallAppPresenting = AnyApp(base: app)
			})
			
			// 详情
			alert.addAction(UIAlertAction(title: .localized("Details"), style: .default) { _ in
				selectedInfoAppPresenting = AnyApp(base: app)
			})
			
			// 打包
			alert.addAction(UIAlertAction(title: .localized("Package"), style: .default) { _ in
				selectedInstallAppPresenting = AnyApp(base: app, archive: true)
			})
			
			// 分享
			alert.addAction(UIAlertAction(title: "分享", style: .default) { _ in
				_shareApp(app)
			})
			
			// 删除
			alert.addAction(UIAlertAction(title: .localized("Delete"), style: .destructive) { _ in
				print("🗑️ [LibraryCellView] 未签名应用Action Sheet删除按钮被点击: \(app.name ?? "Unknown")")
				Storage.shared.deleteApp(for: app)
			})
		}
		
		// 取消
		alert.addAction(UIAlertAction(title: .localized("Cancel"), style: .cancel))
		
		// iPad支持
		if let popover = alert.popoverPresentationController {
			popover.sourceView = UIApplication.topViewController()?.view
			popover.sourceRect = CGRect(x: UIScreen.main.bounds.midX, y: UIScreen.main.bounds.midY, width: 0, height: 0)
			popover.permittedArrowDirections = []
		}
		
		UIApplication.topViewController()?.present(alert, animated: true)
	}
	
	// MARK: - Share Functionality
	private func _shareApp(_ app: AppInfoPresentable) {
		print("📤 [LibraryCellView] 分享应用: \(app.name ?? "Unknown")")
		
		// 显示加载提示
		let loadingAlert = UIAlertController(title: "正在准备分享", message: "请稍候...", preferredStyle: .alert)
		UIApplication.topViewController()?.present(loadingAlert, animated: true)
		
		Task {
			do {
				// 使用ArchiveHandler创建IPA文件
				let viewModel = InstallerStatusViewModel(isIdevice: false)
				let handler = ArchiveHandler(app: app, viewModel: viewModel)
				
				// 移动应用到临时目录
				try await handler.move()
				
				// 创建IPA文件
				let packageUrl = try await handler.archive()
				print("📦 [LibraryCellView] 已创建IPA文件: \(packageUrl.path)")
				
				// 检查文件是否存在
				guard FileManager.default.fileExists(atPath: packageUrl.path) else {
					throw NSError(domain: "ShareError", code: 1, userInfo: [NSLocalizedDescriptionKey: "IPA文件创建失败"])
				}
				
				await MainActor.run {
					// 关闭加载提示
					loadingAlert.dismiss(animated: true) {
						// 创建分享控制器，添加更好的错误处理
						let activityViewController = UIActivityViewController(
							activityItems: [packageUrl],
							applicationActivities: nil
						)
						
						// 排除一些可能有问题的分享选项，特别是QQ相关的
						activityViewController.excludedActivityTypes = [
							.addToReadingList,
							.assignToContact,
							.openInIBooks,
							.postToVimeo,
							.postToWeibo,
							.postToFlickr,
							.postToTencentWeibo,
							// 排除QQ分享，因为它经常出现连接问题
							UIActivity.ActivityType("com.tencent.mqq.ShareExtension"),
							UIActivity.ActivityType("com.tencent.xin.sharetimeline"),
							UIActivity.ActivityType("com.tencent.mqq.api.ShareToQQ")
						]
						
						// iPad支持
						if let popover = activityViewController.popoverPresentationController {
							popover.sourceView = UIApplication.topViewController()?.view
							popover.sourceRect = CGRect(x: UIScreen.main.bounds.midX, y: UIScreen.main.bounds.midY, width: 0, height: 0)
							popover.permittedArrowDirections = []
						}
						
						// 添加完成回调来处理分享结果
						activityViewController.completionWithItemsHandler = { activityType, completed, returnedItems, error in
							if let error = error {
								print("❌ [LibraryCellView] 分享过程中出现错误: \(error.localizedDescription)")
								// 如果是QQ相关的错误，显示特殊提示
								if error.localizedDescription.contains("QQ") || error.localizedDescription.contains("tencent") {
									DispatchQueue.main.async {
										let alert = UIAlertController(
											title: "分享提示", 
											message: "QQ分享可能遇到问题，建议使用其他分享方式（如AirDrop、邮件等）", 
											preferredStyle: .alert
										)
										alert.addAction(UIAlertAction(title: "确定", style: .default))
										UIApplication.topViewController()?.present(alert, animated: true)
									}
								}
							} else if completed {
								print("✅ [LibraryCellView] 分享成功: \(activityType?.rawValue ?? "未知方式")")
							} else {
								print("ℹ️ [LibraryCellView] 用户取消了分享")
							}
						}
						
						// 延迟一点时间再显示，避免与加载提示冲突
						DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
							UIApplication.topViewController()?.present(activityViewController, animated: true)
						}
					}
				}
				
			} catch {
				print("❌ [LibraryCellView] 分享失败: \(error)")
				await MainActor.run {
					loadingAlert.dismiss(animated: true) {
						// 提供备用分享选项
						let errorAlert = UIAlertController(title: "分享失败", message: "\(error.localizedDescription)\n\n您可以选择其他分享方式：", preferredStyle: .alert)
						
						// 添加备用分享选项
						errorAlert.addAction(UIAlertAction(title: "复制文件路径", style: .default) { _ in
							self._copyAppPathToClipboard(app)
						})
						
						errorAlert.addAction(UIAlertAction(title: "使用文件应用", style: .default) { _ in
							self._openInFilesApp(app)
						})
						
						errorAlert.addAction(UIAlertAction(title: "确定", style: .cancel))
						
						UIApplication.topViewController()?.present(errorAlert, animated: true)
					}
				}
			}
		}
	}
	
	// MARK: - Backup Share Methods
	private func _copyAppPathToClipboard(_ app: AppInfoPresentable) {
		guard let appDirectory = Storage.shared.getAppDirectory(for: app) else {
			let alert = UIAlertController(title: "错误", message: "无法获取应用路径", preferredStyle: .alert)
			alert.addAction(UIAlertAction(title: "确定", style: .default))
			UIApplication.topViewController()?.present(alert, animated: true)
			return
		}
		
		UIPasteboard.general.string = appDirectory.path
		
		let alert = UIAlertController(title: "已复制", message: "应用路径已复制到剪贴板", preferredStyle: .alert)
		alert.addAction(UIAlertAction(title: "确定", style: .default))
		UIApplication.topViewController()?.present(alert, animated: true)
	}
	
	private func _openInFilesApp(_ app: AppInfoPresentable) {
		guard let appDirectory = Storage.shared.getAppDirectory(for: app) else {
			let alert = UIAlertController(title: "错误", message: "无法获取应用路径", preferredStyle: .alert)
			alert.addAction(UIAlertAction(title: "确定", style: .default))
			UIApplication.topViewController()?.present(alert, animated: true)
			return
		}
		
		// 打开文件应用并导航到应用目录
		let documentPicker = UIDocumentPickerViewController(forExporting: [appDirectory])
		documentPicker.shouldShowFileExtensions = true
		
		if let popover = documentPicker.popoverPresentationController {
			popover.sourceView = UIApplication.topViewController()?.view
			popover.sourceRect = CGRect(x: UIScreen.main.bounds.midX, y: UIScreen.main.bounds.midY, width: 0, height: 0)
			popover.permittedArrowDirections = []
		}
		
		UIApplication.topViewController()?.present(documentPicker, animated: true)
	}
	
}
