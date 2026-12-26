//
//  SettingsView.swift
//  Feather
//
//  Created by samara on 10.04.2025.
//

import SwiftUI
import NimbleViews
import UIKit
import Darwin
import IDeviceSwift
import Zip
import Foundation

// MARK: - View
struct SettingsView: View {
    @State private var _currentIcon: String? = UIApplication.shared.alternateIconName
    @State private var _isFileImporterPresenting = false
    @Environment(\.colorScheme) private var colorScheme
    @State private var _isQQGroupSelectionPresenting = false
    @State private var _isQQGroupListPresenting = false
    @AppStorage("Feather.keepAliveInBackground") private var _keepAliveInBackground: Bool = false
    @ObservedObject private var _socialLinkService = SocialLinkService.shared
    @EnvironmentObject private var _agreementManager: AgreementManager
    
    private let _githubUrl = "https://github.com/khcrysalis/Feather"
    
    // MARK: Body
    var body: some View {
        NBNavigationView("") {
            VStack(spacing: 0) {
                Form {
                    // 证书管理（包含设备信息）
                    _certificateSection()
                    
                    // 帮助功能
                    _helpSection()
                    
                    // 导入和传输
                    _importTransferSection()
                    
                    // 安装设置和存档与储存
                    _installationArchiveSection()
                    
                    // 应用设置
                    _appSettingsSection()
                    
                    // 社区和官网
                    _communitySection()
                    
                    // 应用信息
                    _appInfoSection()
                }
                .formStyle(.grouped)
            }
            .safeAreaInset(edge: .top) { _topBar() }
        }
        .sheet(isPresented: $_isFileImporterPresenting) {
            FileImporterRepresentableView(
                allowedContentTypes: [.item],
                onDocumentsPicked: { urls in
                    _importFiles(urls)
                }
            )
            .ignoresSafeArea()
        }
        .overlay(
            Group {
                if _isQQGroupSelectionPresenting {
                    QQGroupBottomSheetView(isPresented: $_isQQGroupSelectionPresenting)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .animation(.easeInOut(duration: 0.3), value: _isQQGroupSelectionPresenting)
                }
            }
        )
        .overlay(
            Group {
                if _isQQGroupListPresenting {
                    QQGroupListBottomSheetView(isPresented: $_isQQGroupListPresenting)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .animation(.easeInOut(duration: 0.3), value: _isQQGroupListPresenting)
                }
            }
        )
        .onAppear {
            if _socialLinkService.links.isEmpty {
                _socialLinkService.fetchLinks()
            }
        }
    }
    
    // MARK: - 文件导入功能
    private func _showFileImporter() {
        _isFileImporterPresenting = true
    }
    
    
    private func _importFiles(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        
        let downloadsDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("Downloads") ?? FileManager.default.temporaryDirectory
        
        // 确保下载目录存在
        do {
            try FileManager.default.createDirectory(at: downloadsDirectory, withIntermediateDirectories: true, attributes: nil)
        } catch {
            print("Failed to create downloads directory: \(error)")
            return
        }
        
        var successCount = 0
        var errorCount = 0
        var certificateImportCount = 0
        
        for url in urls {
            do {
                let fileName = url.lastPathComponent
                let fileExtension = url.pathExtension.lowercased()
                
                // 检查是否是ZIP文件
                if fileExtension == "zip" {
                    // 尝试从ZIP文件中提取证书
                    if let certificateFiles = _extractCertificatesFromZip(url) {
                        // 显示密码输入弹窗，异步导入证书
                        _importCertificateFiles(p12URL: certificateFiles.p12URL, 
                                              provisionURL: certificateFiles.provisionURL, 
                                              certificateName: fileName.replacingOccurrences(of: ".zip", with: ""))
                        // 不在这里增加计数，等用户真正导入成功后再计数
                        print("Found certificate in ZIP, waiting for user to input password: \(fileName)")
                        continue
                    }
                }
                
                // 普通文件导入逻辑
                let destinationURL = downloadsDirectory.appendingPathComponent(fileName)
                let finalDestinationURL = _getUniqueFileName(for: destinationURL)
                
                // 复制文件到下载目录
                try FileManager.default.copyItem(at: url, to: finalDestinationURL)
                successCount += 1
                
                print("Successfully imported: \(fileName)")
            } catch {
                print("Failed to import \(url.lastPathComponent): \(error)")
                errorCount += 1
            }
        }
        
        // 显示导入结果（只显示普通文件的导入结果，证书导入结果在密码弹窗中显示）
        DispatchQueue.main.async {
            if successCount > 0 && errorCount == 0 {
                UIAlertController.showAlertWithOk(
                    title: .localized("Import Successful"),
                    message: .localized("Successfully imported %d file(s)", arguments: successCount)
                )
            } else if successCount > 0 && errorCount > 0 {
                UIAlertController.showAlertWithOk(
                    title: .localized("Import Partially Successful"),
                    message: .localized("Successfully imported %d file(s), failed to import %d file(s)", arguments: successCount, errorCount)
                )
            } else if errorCount > 0 {
                UIAlertController.showAlertWithOk(
                    title: .localized("Import Failed"),
                    message: .localized("Failed to import all files")
                )
            }
            // 如果没有普通文件需要导入，不显示任何提示（证书导入会单独显示提示）
        }
    }
    
    private func _getUniqueFileName(for url: URL) -> URL {
        let directory = url.deletingLastPathComponent()
        let fileName = url.lastPathComponent
        let nameWithoutExtension = url.deletingPathExtension().lastPathComponent
        let pathExtension = url.pathExtension
        
        var finalURL = url
        var counter = 1
        
        while FileManager.default.fileExists(atPath: finalURL.path) {
            let newFileName = pathExtension.isEmpty ? 
                "\(nameWithoutExtension)_\(counter)" : 
                "\(nameWithoutExtension)_\(counter).\(pathExtension)"
            finalURL = directory.appendingPathComponent(newFileName)
            counter += 1
        }
        
        return finalURL
    }
}

// MARK: - View extension
extension SettingsView {
    // MARK: - 顶部标题栏
    @ViewBuilder
    private func _topBar() -> some View {
        ZStack {
            (colorScheme == .dark ? Color(.systemGray6) : Color(red: 0.25, green: 0.77, blue: 0.97)).ignoresSafeArea(edges: .top)
            Text(.localized("设置"))
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
        }
        .frame(height: 56)
    }
    
    // MARK: - 证书管理（包含设备信息）
    @ViewBuilder
    private func _certificateSection() -> some View {
        Section {
            // 设备信息卡片
            DeviceInfoCardView()
            
            NavigationLink(destination: CertificatesView()) {
                Text(.localized("证书管理"))
                    .foregroundColor(.primary)
            }
        }
    }
    
    // MARK: - 帮助功能
    @ViewBuilder
    private func _helpSection() -> some View {
        Section {
            NavigationLink(destination: AboutView()) {
                HStack {
                    Image(systemName: "info.circle")
                        .foregroundColor(.blue)
                        .frame(width: 20)
                    Text(.localized("关于我们"))
                        .foregroundColor(.primary)
                    Spacer()
                }
            }
            
            Button {
                _openCertificateRedemptionCode()
            } label: {
                HStack {
                    Image(systemName: "gift")
                        .foregroundColor(.accentColor)
                        .frame(width: 20)
                    Text(.localized("获取证书兑换码"))
                        .foregroundColor(.accentColor)
                    Spacer()
                }
            }
            
            Button {
                _openUsageTutorial()
            } label: {
                HStack {
                    Image(systemName: "book")
                        .foregroundColor(.accentColor)
                        .frame(width: 20)
                    Text(.localized("查看使用教程"))
                        .foregroundColor(.accentColor)
                    Spacer()
                }
            }
        }
    }
    
    // MARK: - 导入和传输
    @ViewBuilder
    private func _importTransferSection() -> some View {
        Section {
            Button {
                _showFileImporter()
            } label: {
                HStack {
                    Text(.localized("导入文件"))
                        .foregroundColor(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            }
            
            NavigationLink(destination: ConfigurationView()) {
                Text(.localized("签名默认配置"))
                    .foregroundColor(.primary)
            }
        }
    }
    
    // MARK: - 应用设置
    @ViewBuilder
    private func _appSettingsSection() -> some View {
        Section {
            NavigationLink(destination: AppearanceView()) {
                Text(.localized("主题"))
                    .foregroundColor(.primary)
            }
            
            
            HStack {
                Text(.localized("保持后台运行"))
                    .foregroundColor(.primary)
                Spacer()
                Toggle("", isOn: $_keepAliveInBackground)
                    .labelsHidden()
            }
            
            Button(action: {
                _agreementManager.resetAgreementStatus()
            }) {
                HStack {
                    Text("重置服务协议")
                        .foregroundColor(.red)
                    Spacer()
                }
            }
            
            NavigationLink(destination: StorageSpaceView()) {
                Text(.localized("存储空间"))
                    .foregroundColor(.primary)
            }
        }
    }
    
    // MARK: - 社区/支持部分
    @ViewBuilder
    private func _communitySection() -> some View {
        Section {
            Button {
                _isQQGroupSelectionPresenting = true
            } label: {
                HStack {
                    Text(.localized("加入QQ交流群"))
                        .foregroundColor(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            }
            
            Button {
                // 加入Telegram交流群
                if let telegramLink = _socialLinkService.getLinkByType("telegram") {
                    UIApplication.open(telegramLink.url)
                } else {
                    // 如果没有配置，使用默认链接
                    UIApplication.open("https://t.me/feather_group")
                }
            } label: {
                HStack {
                    Text(.localized("加入 Telegram 交流群"))
                        .foregroundColor(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            }
            
            Button {
                // 秒签官网
                if let websiteLink = _socialLinkService.getLinkByType("website") {
                    UIApplication.open(websiteLink.url)
                } else {
                    // 如果没有配置，使用默认链接
                    UIApplication.open("https://qingsongqian.com")
                }
            } label: {
                HStack {
                    Text(.localized("秒签官网"))
                        .foregroundColor(.primary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            }
        }
    }
    
    
    // MARK: - 应用信息部分
    @ViewBuilder
    private func _appInfoSection() -> some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text("V \(Bundle.main.version)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(Bundle.main.bundleIdentifier ?? "未知")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, 8)
        }
    }
    
    @ViewBuilder
    private func _feedback() -> some View {
        Section {
            NavigationLink(destination: AboutView()) {
                Label {
                    Text(.localized("About Us"))
                } icon: {
                    Image(uiImage: AppIconView.altImage(_currentIcon))
                        .appIconStyle(size: 23)
                }
            }
            
            // 移除GitHub跳转弹窗功能
            // Button(.localized("Submit Feedback"), systemImage: "safari") {
			//	let bugAction: UIAlertAction = .init(title: .localized("Bug Report"), style: .default) { _ in
			//		UIApplication.open(_makeGitHubIssueURL(url: _githubUrl))
			//	}
			//	
			//	let chooseAction: UIAlertAction = .init(title: .localized("Other"), style: .default) { _ in
			//		UIApplication.open(URL(string: "\(_githubUrl)/issues/new/choose")!)
			//	}
			//	
			//	UIAlertController.showAlertWithCancel(
			//		title: .localized("Submit Feedback"),
			//		message: nil,
			//		actions: [bugAction, chooseAction]
			//	)
            // }
            // Button(.localized("GitHub Repository"), systemImage: "safari") {
            //     UIApplication.open(_githubUrl)
            // }
        } footer: {
            Text(.localized("If any issues occur within the app please report it via the GitHub repository. When submitting an issue, make sure to submit detailed information."))
        }
    }
    
    @ViewBuilder
    private func _directories() -> some View {
        NBSection(.localized("Misc")) {
            Button(.localized("Open Documents"), systemImage: "folder") {
                UIApplication.open(URL.documentsDirectory.toSharedDocumentsURL()!)
            }
            Button(.localized("Open Archives"), systemImage: "folder") {
                UIApplication.open(FileManager.default.archives.toSharedDocumentsURL()!)
            }
            Button(.localized("Open Certificates"), systemImage: "folder") {
                UIApplication.open(FileManager.default.certificates.toSharedDocumentsURL()!)
            }
        } footer: {
            Text(.localized("All of the apps files are contained in the documents directory, here are some quick links to these."))
        }
    }
    
    private func _makeGitHubIssueURL(url: String) -> String {
        var configurationSection = "### App Configuration:\n"
		
        switch UserDefaults.standard.integer(forKey: "Feather.installationMethod") {
        case 0: // Server
            let serverMethod = UserDefaults.standard.integer(forKey: "Feather.serverMethod")
            let ipFix = UserDefaults.standard.bool(forKey: "Feather.ipFix")
            let serverType = (serverMethod == 0) ? "Fully Local" : "Semi Local"
            configurationSection += "- Install method: `Server`\n"
            configurationSection += "  - Server type: `\(serverType)`\n"
            configurationSection += "  - IP Fix: `\(ipFix)`\n"
        case 1: // idevice
            let pairingPath = HeartbeatManager.pairingFile()
            let pairingExists = FileManager.default.fileExists(atPath: pairingPath)
            let pairingStatus = pairingExists ? "`Present`" : "`Not Present`"
            configurationSection += "- Install method: `idevice`\n"
            configurationSection += "  - Pairing file: \(pairingStatus)\n"
        default:
            configurationSection += "- Install method: `Unknown`\n"
        }
        
        let body = """
		### Device Information
		- Device: `\(MobileGestalt().getStringForName("PhysicalHardwareNameString") ?? "Unknown")`
		- iOS Version: `\(UIDevice.current.systemVersion)`
		- App Version: `\(Bundle.main.version)`
		
		\(configurationSection)
		
		### Issue Description
		<!-- Describe your issue here -->
		
		### Steps to Reproduce
		1. 
		2. 
		3. 
		
		### Expected Behavior
		
		### Actual Behavior
		"""
        let encodedTitle = "[Bug] replace this with a descriptive title "
			.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        let encodedBody = body
			.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
        return "\(url)/issues/new?template=bug.yml&title=\(encodedTitle)&text=\(encodedBody)"
    }
    
    // MARK: - 安装设置和存档与储存
    @ViewBuilder
    private func _installationArchiveSection() -> some View {
        Section {
            NavigationLink(destination: InstallationView()) {
                Text(.localized("安装设置"))
                    .foregroundColor(.primary)
            }
            
            NavigationLink(destination: ArchiveView()) {
                Text(.localized("存档与储存"))
                    .foregroundColor(.primary)
            }
        }
    }
    
    // MARK: - 帮助功能实现
    private func _openCertificateRedemptionCode() {
        // 直接打开证书兑换码页面
        if let websiteLink = _socialLinkService.getLinkByType("website") {
            UIApplication.open(websiteLink.url)
        } else {
            // 如果没有配置，使用默认链接
            UIApplication.open("https://qingsongqian.com")
        }
    }
    
    private func _openUsageTutorial() {
        // 直接打开使用教程页面
        if let websiteLink = _socialLinkService.getLinkByType("website") {
            UIApplication.open(websiteLink.url)
        } else {
            // 如果没有配置，使用默认链接
            UIApplication.open("https://qingsongqian.com")
        }
    }
    
    // MARK: - 证书导入功能
    private func _extractCertificatesFromZip(_ zipURL: URL) -> (p12URL: URL, provisionURL: URL)? {
        let tempDir = FileManager.default.temporaryDirectory
        let extractDir = tempDir.appendingPathComponent("cert_extract_\(UUID().uuidString)")
        
        do {
            // 创建解压目录
            try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
            
            // 使用Zip库解压ZIP文件
            try Zip.unzipFile(zipURL, destination: extractDir, overwrite: true, password: nil)
            
            // 查找解压后的文件
            let contents = try FileManager.default.contentsOfDirectory(at: extractDir, includingPropertiesForKeys: nil)
            
            var p12URL: URL?
            var provisionURL: URL?
            
            for fileURL in contents {
                let fileExtension = fileURL.pathExtension.lowercased()
                if fileExtension == "p12" {
                    p12URL = fileURL
                } else if fileExtension == "mobileprovision" {
                    provisionURL = fileURL
                }
            }
            
            if let p12 = p12URL, let provision = provisionURL {
                print("✅ [Settings] 从ZIP中提取证书文件成功: P12=\(p12.path), Provision=\(provision.path)")
                return (p12URL: p12, provisionURL: provision)
            } else {
                print("❌ [Settings] ZIP文件中未找到证书文件")
                // 清理临时文件
                try? FileManager.default.removeItem(at: extractDir)
                return nil
            }
        } catch {
            print("❌ [Settings] 解压ZIP文件失败: \(error.localizedDescription)")
            // 清理临时文件
            try? FileManager.default.removeItem(at: extractDir)
            return nil
        }
    }
    
    private func _importCertificateFiles(p12URL: URL, provisionURL: URL, certificateName: String) {
        // 显示密码输入弹窗
        let alert = UIAlertController(title: "输入证书密码", message: "请输入证书 \(certificateName) 的密码", preferredStyle: .alert)
        
        alert.addTextField { textField in
            textField.placeholder = "证书密码"
            textField.isSecureTextEntry = true
            textField.text = "1" // 默认密码
        }
        
        let confirmAction = UIAlertAction(title: "确定", style: .default) { _ in
            guard let password = alert.textFields?.first?.text, !password.isEmpty else {
                UIAlertController.showAlertWithOk(
                    title: "错误",
                    message: "请输入证书密码"
                )
                return
            }
            
            // 先验证密码
            if !FR.checkPasswordForCertificate(for: p12URL, with: password, using: provisionURL) {
                UIAlertController.showAlertWithOk(
                    title: "密码错误",
                    message: "证书密码不正确，请重新输入"
                )
                return
            }
            
            // 密码验证通过，使用FR.handleCertificateFiles导入证书
            FR.handleCertificateFiles(
                p12URL: p12URL,
                provisionURL: provisionURL,
                p12Password: password,
                certificateName: certificateName
            ) { error in
                DispatchQueue.main.async {
                    if let error = error {
                        print("❌ [Settings] 证书导入失败: \(error.localizedDescription)")
                        UIAlertController.showAlertWithOk(
                            title: "导入失败",
                            message: "证书导入失败: \(error.localizedDescription)"
                        )
                    } else {
                        print("✅ [Settings] 证书导入成功: \(certificateName)")
                        UIAlertController.showAlertWithOk(
                            title: "导入成功",
                            message: "证书 \(certificateName) 导入成功"
                        )
                    }
                }
            }
        }
        
        let cancelAction = UIAlertAction(title: "取消", style: .cancel)
        
        alert.addAction(confirmAction)
        alert.addAction(cancelAction)
        
        // 显示弹窗
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(alert, animated: true)
        }
    }
    
    // MARK: - 辅助函数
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
            return "bubble.left.and.bubble.right"
        case "qq_group":
            return "person.3.fill"
        case "wechat":
            return "message.circle"
        case "weibo":
            return "text.bubble"
        default:
            return "link"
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
            return Color(red: 0.2, green: 0.6, blue: 1.0)
        case "qq_group":
            return Color(red: 0.0, green: 0.7, blue: 1.0)
        case "wechat":
            return Color(red: 0.0, green: 0.8, blue: 0.0)
        case "weibo":
            return Color(red: 1.0, green: 0.3, blue: 0.2)
        default:
            return .gray
        }
    }
}
