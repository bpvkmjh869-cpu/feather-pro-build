//
//  AboutView.swift
//  Feather
//
//  Created by samara on 30.04.2025.
//

import SwiftUI
import NimbleViews
import NimbleJSON

// MARK: - Extension: Model
extension AboutView {
	struct CreditsModel: Codable, Hashable {
		let name: String?
		let desc: String?
		let github: String
	}
	
	struct AppInfo: Codable {
		let name: String
		let version: String
		let build: String
		let description: String
	}
	
	struct WebsiteInfo: Codable {
		let url: String
		let description: String
	}
	
	struct SocialLink: Codable, Identifiable {
		let id: Int
		let type: String
		let name: String
		let url: String
		let description: String?
		let icon: String?
	}
	
	struct APIResponse<T: Codable>: Codable {
		let success: Bool
		let data: T?
		let message: String?
	}
}

// MARK: - View
struct AboutView: View {
	typealias CreditsDataHandler = Result<[CreditsModel], Error>
	private let _dataService = NBFetchService()
	
	@State private var _credits: [CreditsModel] = []
	@State private var _donators: [CreditsModel] = []
	@State private var _appInfo: AppInfo?
	@State private var _websiteInfo: WebsiteInfo?
	@State private var _socialLinks: [SocialLink] = []
	@State var isLoading = true
	@State var isLoadingAppInfo = true
	@State var isLoadingWebsite = true
	@State var isLoadingSocialLinks = true
	@State var showAppDescription = false
	
	private let _creditsUrl = "https://raw.githubusercontent.com/khcrysalis/project-credits/refs/heads/main/feather/creditsv2.json"
	private let _donatorsUrl = "https://raw.githubusercontent.com/khcrysalis/project-credits/refs/heads/main/sponsors/credits.json"
	private let _apiBaseUrl = APIConfig.baseURL + APIConfig.apiPrefix
	
	// MARK: Body
	var body: some View {
		NBList(.localized("About")) {
			// 应用信息部分
			Section {
				VStack(spacing: 16) {
					Image(uiImage: AppIconView.altImage(UIApplication.shared.alternateIconName))
						.appIconStyle(size: 80)
					
					if isLoadingAppInfo {
						VStack(spacing: 8) {
							Rectangle()
								.fill(Color.gray.opacity(0.3))
								.frame(width: 120, height: 24)
								.cornerRadius(4)
								.shimmer()
							
							Rectangle()
								.fill(Color.gray.opacity(0.3))
								.frame(width: 80, height: 16)
								.cornerRadius(4)
								.shimmer()
						}
					} else {
						Text(_appInfo?.name ?? "秒签")
							.font(.largeTitle)
							.bold()
							.foregroundStyle(Color.accentColor)
						
						HStack(spacing: 4) {
							Text(.localized("Version"))
							Text(_appInfo?.version ?? Bundle.main.version)
						}
						.font(.footnote)
						.foregroundStyle(.secondary)
					}
					
					Button {
						showAppDescription = true
					} label: {
						Text("View Patch Notes")
							.foregroundColor(.red)
							.font(.caption)
					}
				}
				.frame(maxWidth: .infinity)
				.padding(.vertical, 20)
			}
			.listRowBackground(EmptyView())
			
			// 官方网站部分
			NBSection("官方网站") {
				if isLoadingWebsite {
					HStack {
						Rectangle()
							.fill(Color.gray.opacity(0.3))
							.frame(width: 40, height: 40)
							.cornerRadius(8)
							.shimmer()
						
						VStack(alignment: .leading, spacing: 4) {
							Rectangle()
								.fill(Color.gray.opacity(0.3))
								.frame(width: 80, height: 16)
								.cornerRadius(4)
								.shimmer()
							
							Rectangle()
								.fill(Color.gray.opacity(0.3))
								.frame(width: 200, height: 12)
								.cornerRadius(4)
								.shimmer()
						}
						
						Spacer()
						
						Rectangle()
							.fill(Color.gray.opacity(0.3))
							.frame(width: 16, height: 16)
							.cornerRadius(2)
							.shimmer()
					}
				} else {
					Button {
						UIApplication.open(_websiteInfo?.url ?? "https://qingsongqian.com")
					} label: {
						HStack {
							Image(uiImage: AppIconView.altImage(UIApplication.shared.alternateIconName))
								.appIconStyle(size: 40)
							
							VStack(alignment: .leading, spacing: 4) {
								Text("官方网站")
									.font(.headline)
									.foregroundColor(.primary)
								
								Text(_websiteInfo?.description ?? "查看产品介绍、更新日志与相关资源")
									.font(.caption)
									.foregroundColor(.secondary)
							}
							
							Spacer()
							
							Image(systemName: "arrow.up.right")
								.foregroundColor(.secondary)
						}
					}
				}
			}
			
			// 加入我们部分
			NBSection("加入我们") {
				if isLoadingSocialLinks {
					ForEach(0..<4, id: \.self) { _ in
						HStack {
							Rectangle()
								.fill(Color.gray.opacity(0.3))
								.frame(width: 40, height: 40)
								.cornerRadius(20)
								.shimmer()
							
							VStack(alignment: .leading, spacing: 4) {
								Rectangle()
									.fill(Color.gray.opacity(0.3))
									.frame(width: 120, height: 16)
									.cornerRadius(4)
									.shimmer()
								
								Rectangle()
									.fill(Color.gray.opacity(0.3))
									.frame(width: 200, height: 12)
									.cornerRadius(4)
									.shimmer()
							}
							
							Spacer()
							
							Rectangle()
								.fill(Color.gray.opacity(0.3))
								.frame(width: 16, height: 16)
								.cornerRadius(2)
								.shimmer()
						}
					}
				} else {
					ForEach(_socialLinks) { link in
						Button {
							UIApplication.open(link.url)
						} label: {
							HStack {
								// 优先使用平台logo图片，否则使用系统图标
								Group {
									if let logoImage = _getLogoImageForType(link.type),
									   UIImage(named: logoImage) != nil {
										Image(logoImage)
											.resizable()
											.aspectRatio(contentMode: .fit)
									} else {
										Image(systemName: _getIconForType(link.type))
									}
								}
								.foregroundColor(_getColorForType(link.type))
								.frame(width: 40, height: 40)
								.background(_getColorForType(link.type).opacity(0.1))
								.clipShape(Circle())
								
								VStack(alignment: .leading, spacing: 4) {
									Text(link.name)
										.font(.headline)
										.foregroundColor(.primary)
									
									Text(link.description ?? "")
										.font(.caption)
										.foregroundColor(.secondary)
								}
								
								Spacer()
								
								Image(systemName: "arrow.up.right")
									.foregroundColor(.secondary)
							}
						}
					}
				}
			}
			
			// 特别感谢部分
			NBSection("Special thanks!") {
				Text("衷心感谢原始 🪶 开发团队,没有你们就没有今天的成果!")
					.font(.body)
					.foregroundColor(.primary)
					.padding(.vertical, 8)
			}
		}
		.task {
			await _fetchAllData()
		}
		.sheet(isPresented: $showAppDescription) {
			AppDescriptionSheet(appInfo: _appInfo)
		}
	}
	
	private func _fetchAllData() async {
		// 并行加载所有数据
		await withTaskGroup(of: Void.self) { group in
			// 加载应用信息
			group.addTask {
				await _loadAppInfo()
			}
			
			// 加载官网信息
			group.addTask {
				await _loadWebsiteInfo()
			}
			
			// 加载社交链接
			group.addTask {
				await _loadSocialLinks()
			}
			
			// 加载原有的credits数据
			group.addTask {
				await _loadCreditsData()
			}
			
			// 等待所有任务完成
			for await _ in group {}
		}
		
		await MainActor.run {
			isLoading = false
		}
	}
	
	private func _loadAppInfo() async {
		do {
			let url = URL(string: "\(_apiBaseUrl)/public/app-info")!
			let (data, _) = try await URLSession.shared.data(from: url)
			let response = try JSONDecoder().decode(APIResponse<AppInfo>.self, from: data)
			
			await MainActor.run {
				self._appInfo = response.data
				self.isLoadingAppInfo = false
			}
		} catch {
			print("❌ 加载应用信息失败: \(error)")
			await MainActor.run {
				self.isLoadingAppInfo = false
			}
		}
	}
	
	private func _loadWebsiteInfo() async {
		do {
			let url = URL(string: "\(_apiBaseUrl)/public/website-info")!
			let (data, _) = try await URLSession.shared.data(from: url)
			let response = try JSONDecoder().decode(APIResponse<WebsiteInfo>.self, from: data)
			
			await MainActor.run {
				self._websiteInfo = response.data
				self.isLoadingWebsite = false
			}
		} catch {
			print("❌ 加载官网信息失败: \(error)")
			await MainActor.run {
				self.isLoadingWebsite = false
			}
		}
	}
	
	private func _loadSocialLinks() async {
		do {
			let url = URL(string: "\(_apiBaseUrl)/public/social-links")!
			let (data, _) = try await URLSession.shared.data(from: url)
			let response = try JSONDecoder().decode(APIResponse<[SocialLink]>.self, from: data)
			
			await MainActor.run {
				self._socialLinks = response.data ?? []
				self.isLoadingSocialLinks = false
			}
		} catch {
			print("❌ 加载社交链接失败: \(error)")
			await MainActor.run {
				self.isLoadingSocialLinks = false
			}
		}
	}
	
	private func _loadCreditsData() async {
		await withTaskGroup(of: (String, CreditsDataHandler).self) { group in
			group.addTask { return await _fetchCredits(self._creditsUrl, using: _dataService) }
			group.addTask { return await _fetchCredits(self._donatorsUrl, using: _dataService) }
			
			for await (type, result) in group {
				await MainActor.run {
					switch result {
					case .success(let data):
						if type == "credits" {
							self._credits = data
						} else {
							self._donators = data
						}
					case .failure(_): break
					}
				}
			}
		}
	}
	
	private func _fetchCredits(_ urlString: String, using service: NBFetchService) async -> (String, CreditsDataHandler) {
		let type = urlString == _creditsUrl 
		? "credits"
		: "donators"
		
		return await withCheckedContinuation { continuation in
			service.fetch(from: urlString) { (result: CreditsDataHandler) in
				continuation.resume(returning: (type, result))
			}
		}
	}
}

// MARK: - Extension: view
extension AboutView {
	@ViewBuilder
	private func _credit(
		name: String?,
		desc: String?,
		github: String
	) -> some View {
		Button {
			UIApplication.open("https://github.com/\(github)")
		} label: {
			HStack {
				FRIconCellView(
					title: name ?? github,
					subtitle: desc ?? "",
					iconUrl: URL(string: "https://github.com/\(github).png")!,
					size: 45,
					isCircle: true
				)
				
				Image(systemName: "arrow.up.right")
					.foregroundColor(.secondary.opacity(0.65))
			}
		}
	}
	
	private func _getIconForType(_ type: String) -> String {
		switch type {
		case "telegram":
			return "paperplane.fill"
		case "website":
			return "globe"
		case "github":
			return "chevron.left.forwardslash.chevron.right"
		case "discord":
			return "bubble.left.and.bubble.right.fill"
		case "qq":
			return "bubble.left.and.bubble.right" // QQ聊天图标
		case "qq_group":
			return "person.3.fill" // QQ群组图标
		case "wechat":
			return "message.circle" // 微信图标
		case "weibo":
			return "text.bubble" // 微博图标
		default:
			return "link"
		}
	}
	
	// 获取平台logo图片
	private func _getLogoImageForType(_ type: String) -> String? {
		switch type {
		case "qq", "qq_group":
			return "qqlogo" // QQ和QQ群都使用QQ logo
		case "wechat":
			return "wechatlogo" // 微信使用微信logo
		default:
			return nil // 其他平台使用系统图标
		}
	}
	
	private func _getColorForType(_ type: String) -> Color {
		switch type {
		case "telegram":
			return .blue
		case "website":
			return .green
		case "github":
			return .black
		case "discord":
			return .purple
		case "qq":
			return Color(red: 0.2, green: 0.6, blue: 1.0) // QQ蓝
		case "qq_group":
			return Color(red: 0.0, green: 0.7, blue: 1.0) // QQ群蓝
		case "wechat":
			return Color(red: 0.0, green: 0.8, blue: 0.0) // 微信绿
		case "weibo":
			return Color(red: 1.0, green: 0.3, blue: 0.2) // 微博红
		default:
			return .gray
		}
	}
}

// MARK: - App Description Sheet
struct AppDescriptionSheet: View {
	let appInfo: AboutView.AppInfo?
	@Environment(\.dismiss) private var dismiss
	
	var body: some View {
		NavigationView {
			ScrollView {
				VStack(alignment: .leading, spacing: 20) {
					// 应用图标和基本信息
					HStack(spacing: 16) {
						Image(uiImage: AppIconView.altImage(UIApplication.shared.alternateIconName))
							.appIconStyle(size: 80)
						
						VStack(alignment: .leading, spacing: 8) {
							Text(appInfo?.name ?? "秒签")
								.font(.title2)
								.bold()
							
							HStack(spacing: 4) {
								Text("版本")
								Text(appInfo?.version ?? Bundle.main.version)
									.foregroundColor(.secondary)
							}
							.font(.subheadline)
							
							HStack(spacing: 4) {
								Text("构建")
								Text(appInfo?.build ?? "3")
									.foregroundColor(.secondary)
							}
							.font(.caption)
						}
						
						Spacer()
					}
					.padding(.horizontal)
					
					Divider()
					
					// 应用描述
					VStack(alignment: .leading, spacing: 12) {
						Text("应用介绍")
							.font(.headline)
							.foregroundColor(.primary)
						
						Text(appInfo?.description ?? "秒签优质软件源，提供丰富的iOS应用资源。支持多种安装方式，包括兑换安装、证书自签等，为用户提供便捷的iOS应用安装体验。")
							.font(.body)
							.foregroundColor(.secondary)
							.lineLimit(nil)
					}
					.padding(.horizontal)
					
					Divider()
					
					// 功能特性
					VStack(alignment: .leading, spacing: 12) {
						Text("主要功能")
							.font(.headline)
							.foregroundColor(.primary)
						
						VStack(alignment: .leading, spacing: 8) {
							FeatureRow(icon: "app.badge", title: "应用管理", description: "支持多种iOS应用的安装和管理")
							FeatureRow(icon: "key.fill", title: "证书签名", description: "支持P12证书自签和兑换安装")
							FeatureRow(icon: "link", title: "软件源", description: "丰富的软件源，提供最新应用")
							FeatureRow(icon: "shield.fill", title: "安全可靠", description: "多重安全验证，确保应用安全")
						}
					}
					.padding(.horizontal)
					
					Spacer(minLength: 20)
				}
			}
			.navigationTitle("应用详情")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .navigationBarTrailing) {
					Button("完成") {
						dismiss()
					}
				}
			}
		}
	}
}

// MARK: - Feature Row
struct FeatureRow: View {
	let icon: String
	let title: String
	let description: String
	
	var body: some View {
		HStack(spacing: 12) {
			Image(systemName: icon)
				.foregroundColor(.accentColor)
				.frame(width: 20)
			
			VStack(alignment: .leading, spacing: 2) {
				Text(title)
					.font(.subheadline)
					.fontWeight(.medium)
				
				Text(description)
					.font(.caption)
					.foregroundColor(.secondary)
			}
			
			Spacer()
		}
	}
}
