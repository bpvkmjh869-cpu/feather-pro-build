//
//  CertificatesView.swift
//  Feather
//
//  Created by samara on 15.04.2025.
//

import SwiftUI
import NimbleViews

// MARK: - View
struct CertificatesView: View {
	@AppStorage("feather.selectedCert") private var _storedSelectedCert: Int = 0
	@Environment(\.presentationMode) var presentationMode
	@Environment(\.colorScheme) private var colorScheme
	
	@State private var _isAddingPresenting = false
	@State private var _isSelectedInfoPresenting: CertificatePair?
	@StateObject private var _cloudCertificateManager = CloudCertificateManager.shared
	@State private var _showCloudCertificates = false
	@State private var _isRedeeming = false

	// MARK: Fetch
	@FetchRequest(
		entity: CertificatePair.entity(),
		sortDescriptors: [NSSortDescriptor(keyPath: \CertificatePair.date, ascending: false)],
		animation: .snappy
	) private var _certificates: FetchedResults<CertificatePair>
	
	//
	private var _bindingSelectedCert: Binding<Int>?
	private var _selectedCertBinding: Binding<Int> {
		_bindingSelectedCert ?? $_storedSelectedCert
	}
	
	init(selectedCert: Binding<Int>? = nil, embedded: Bool = false) {
		self._bindingSelectedCert = selectedCert
		self.embedded = embedded
	}
	
	/// 作为底部标签页嵌入显示时为 true（隐藏返回按钮）
	var embedded: Bool = false
	
	
	// MARK: Body
	var body: some View {
		VStack(spacing: 16) {
			// 自定义标题栏
			_topBar()
			
			// 卡密入口
			_certRedeemBar()
			
			// 主要内容区域
			NBGrid {
				ForEach(Array(_certificates.enumerated()), id: \.element.uuid) { index, cert in
					_cellButton(for: cert, at: index)
				}
			}
			.overlay {
				if _certificates.isEmpty {
					if #available(iOS 17, *) {
						ContentUnavailableView {
							Label(.localized("No Certificates"), systemImage: "questionmark")
						} description: {
							Text(.localized("Get started signing by importing your first certificate."))
						} actions: {
							Button {
								_isAddingPresenting = true
							} label: {
								NBButton(.localized("Import"), style: .text)
							}
						}
					}
				}
			}
		}
		.ignoresSafeArea(edges: .top)
		.navigationBarHidden(true)
		.sheet(item: $_isSelectedInfoPresenting) { cert in
			CertificatesInfoView(cert: cert)
		}
		.sheet(isPresented: $_isAddingPresenting) {
			CertificatesAddView()
				.presentationDetents([.medium])
		}
		.sheet(isPresented: $_showCloudCertificates) {
			CloudCertificatesView()
				.presentationDetents([.medium, .large])
		}
		.sheet(isPresented: $_isRedeeming) {
			CertRedeemView()
		}
	}
}

// MARK: - View extension
extension CertificatesView {
	// MARK: - 动态计算标题栏高度
	private var _topBarHeight: CGFloat {
		let baseHeight: CGFloat = 56 // 基础高度
		
		// 获取安全区域顶部高度
		let safeAreaTop: CGFloat
		if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
		   let window = windowScene.windows.first {
			safeAreaTop = window.safeAreaInsets.top
		} else {
			safeAreaTop = 0
		}
		
		// 根据安全区域顶部高度判断设备类型
		if safeAreaTop >= 44 { // 灵动岛设备 (iPhone 14 Pro系列及以上)
			return baseHeight + safeAreaTop + 8
		} else if safeAreaTop >= 20 { // 刘海屏设备 (iPhone X系列到iPhone 13系列)
			return baseHeight + safeAreaTop + 6
		} else { // 传统设备 (iPhone 8及以下)
			return baseHeight + 16
		}
	}
	@ViewBuilder
	private func _topBar() -> some View {
		ZStack {
			// 恢复原来的背景颜色
			(colorScheme == .dark ? Color(.systemGray6) : Color(red: 0.25, green: 0.77, blue: 0.97)).ignoresSafeArea(edges: .top)
			
			VStack(spacing: 0) {
				// 上方留白区域
				Spacer()
				
				// 下方内容区域
				HStack {
					// 返回按钮
					if !embedded {
						Button {
							presentationMode.wrappedValue.dismiss()
						} label: {
							Image(systemName: "chevron.left")
								.font(.system(size: 20, weight: .semibold))
								.foregroundColor(.white)
								.frame(width: 44, height: 44)
						}
					}
					
					Spacer()
					
					// 标题和副标题
					VStack(spacing: 2) {
						Text(.localized("证书管理"))
							.font(.system(size: 20, weight: .bold))
							.foregroundColor(.white)
						
						Text("\(_certificates.count) 个证书")
							.font(.system(size: 14, weight: .medium))
							.foregroundColor(.white.opacity(0.8))
					}
					
					Spacer()
					
					// 右侧按钮组
					if _bindingSelectedCert == nil {
						HStack(spacing: 8) {
							// 云端证书按钮
							Button {
								_showCloudCertificates = true
								Task {
									let udid = UDIDManager.shared.getDeviceUDID()
									await _cloudCertificateManager.fetchCloudCertificates(udid: udid)
								}
							} label: {
								Image(systemName: "icloud.and.arrow.down")
									.font(.system(size: 18, weight: .semibold))
									.foregroundColor(.white)
									.frame(width: 44, height: 44)
							}
							
							// 添加证书按钮
							Button {
								_isAddingPresenting = true
							} label: {
								Image(systemName: "plus")
									.font(.system(size: 18, weight: .semibold))
									.foregroundColor(.white)
									.frame(width: 44, height: 44)
							}
						}
					} else {
						// 占位符，保持布局平衡
						Spacer()
							.frame(width: 52)
					}
				}
				.padding(.horizontal, 20)
				.padding(.bottom, 16)
			}
		}
		.frame(height: _topBarHeight)
	}
	
	
	@ViewBuilder
	private func _certRedeemBar() -> some View {
		HStack(spacing: 12) {
			Button {
				if let url = URL(string: "https://www.kayougou.com/shop/M4AR8VDB/xcvbu2") {
					UIApplication.shared.open(url)
				}
			} label: {
				HStack(spacing: 6) {
					Image(systemName: "cart")
						.font(.system(size: 15, weight: .semibold))
					Text("获取卡密")
						.font(.system(size: 15, weight: .semibold))
				}
				.frame(maxWidth: .infinity)
				.frame(height: 40)
				.foregroundColor(.white)
				.background(Color.blue)
				.clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
			}
			
			Button {
				_isRedeeming = true
			} label: {
				HStack(spacing: 6) {
					Image(systemName: "key")
						.font(.system(size: 15, weight: .semibold))
					Text("兑换证书")
						.font(.system(size: 15, weight: .semibold))
				}
				.frame(maxWidth: .infinity)
				.frame(height: 40)
				.foregroundColor(.primary)
				.background(Color(.secondarySystemBackground))
				.clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
			}
		}
		.padding(.horizontal, 16)
	}
	
	@ViewBuilder
	private func _cellButton(for cert: CertificatePair, at index: Int) -> some View {
		Button {
			_selectedCertBinding.wrappedValue = index
		} label: {
			CertificatesCellView(
				cert: cert
			)
			.padding()
			.background(
				RoundedRectangle(cornerRadius: 10.5)
					.fill(Color(uiColor: .quaternarySystemFill))
			)
			.overlay(
				RoundedRectangle(cornerRadius: 10.5)
					.strokeBorder(
						_selectedCertBinding.wrappedValue == index ? Color.accentColor : Color.clear,
						lineWidth: 2
					)
			)
			.contextMenu {
				_contextActions(for: cert)
				Divider()
				_actions(for: cert)
			}
			.transaction {
				$0.animation = nil
			}
		}
		.buttonStyle(.plain)
	}
	
	
	@ViewBuilder
	private func _actions(for cert: CertificatePair) -> some View {
		Button(.localized("Delete"), systemImage: "trash", role: .destructive) {
			Storage.shared.deleteCertificate(for: cert)
		}
	}
	
	@ViewBuilder
	private func _contextActions(for cert: CertificatePair) -> some View {
		Button(.localized("Get Info"), systemImage: "info") {
			_isSelectedInfoPresenting = cert
		}
		Divider()
		Button(.localized("Check Revokage"), systemImage: "doc.text") {
			Storage.shared.revokagedCertificate(for: cert)
		}
	}
}

// MARK: - 云端证书视图
struct CloudCertificatesView: View {
	@Environment(\.presentationMode) var presentationMode
	@StateObject private var cloudCertificateManager = CloudCertificateManager.shared
	@State private var showingAlert = false
	@State private var alertMessage = ""
	
	var body: some View {
		NavigationView {
			VStack {
				if cloudCertificateManager.isLoading {
					ProgressView("正在加载云端证书...")
						.frame(maxWidth: .infinity, maxHeight: .infinity)
				} else if cloudCertificateManager.certificates.isEmpty {
					VStack(spacing: 16) {
						Image(systemName: "icloud")
							.font(.system(size: 48))
							.foregroundColor(.secondary)
						
						Text("暂无云端证书")
							.font(.headline)
							.foregroundColor(.secondary)
						
						Text("请联系管理员上传证书到云端")
							.font(.caption)
							.foregroundColor(.secondary)
					}
					.frame(maxWidth: .infinity, maxHeight: .infinity)
				} else {
					List(cloudCertificateManager.certificates) { certificate in
						CloudCertificateRow(certificate: certificate) {
							Task {
								await downloadCertificate(certificate)
							}
						}
					}
				}
			}
			.navigationTitle("云端证书")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .navigationBarLeading) {
					Button("关闭") {
						presentationMode.wrappedValue.dismiss()
					}
				}
			}
		}
		.alert("提示", isPresented: $showingAlert) {
			Button("确定") { }
		} message: {
			Text(alertMessage)
		}
	}
	
	private func downloadCertificate(_ certificate: CloudCertificate) async {
		let udid = UDIDManager.shared.getDeviceUDID()
		
		if let (p12URL, provisionURL) = await cloudCertificateManager.downloadCloudCertificate(id: certificate.id, udid: udid) {
			// 使用统一的证书密码
			let certificatePassword = "1" // 统一密码
			
			// 使用FR.handleCertificateFiles导入证书
			FR.handleCertificateFiles(
				p12URL: p12URL,
				provisionURL: provisionURL,
				p12Password: certificatePassword,
				certificateName: certificate.certificateName
			) { error in
				DispatchQueue.main.async {
					if let error = error {
						self.alertMessage = "证书导入失败: \(error.localizedDescription)"
					} else {
						self.alertMessage = "证书导入成功: \(certificate.certificateName)"
					}
					self.showingAlert = true
				}
			}
		} else {
			alertMessage = "证书下载失败"
			showingAlert = true
		}
	}
}

// MARK: - 云端证书行视图
struct CloudCertificateRow: View {
	let certificate: CloudCertificate
	let onDownload: () -> Void
	
	var body: some View {
		HStack {
			VStack(alignment: .leading, spacing: 4) {
				Text(certificate.certificateName)
					.font(.headline)
				
				if let expirationDate = certificate.expirationDate {
					Text("过期时间: \(expirationDate)")
						.font(.caption)
						.foregroundColor(.secondary)
				}
				
				Text("创建时间: \(certificate.createdAt)")
					.font(.caption)
					.foregroundColor(.secondary)
			}
			
			Spacer()
			
			Button("导入") {
				onDownload()
			}
			.buttonStyle(.borderedProminent)
		}
		.padding(.vertical, 8)
	}
}
