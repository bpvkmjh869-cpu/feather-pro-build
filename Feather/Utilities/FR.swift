//
//  FR.swift
//  Feather
//
//  Created by samara on 22.04.2025.
//

import Foundation.NSURL
import UIKit.UIImage
import Zsign
import NimbleJSON
import AltSourceKit
import IDeviceSwift
import Security

extension Notification.Name {
    static let deviceUDIDUpdated = Notification.Name("Feather.deviceUDIDUpdated")
}

enum FR {
	static func handlePackageFile(
		_ ipa: URL,
		download: Download? = nil,
		completion: @escaping (Error?) -> Void
	) {
		Task.detached {
			let handler = AppFileHandler(file: ipa, download: download)
			
			do {
				try await handler.copy()
				try await handler.extract()
				try await handler.move()
				try await handler.addToDatabase()
				try? await handler.clean()
				await MainActor.run {
					completion(nil)
				}
			} catch {
				try? await handler.clean()
				await MainActor.run {
					completion(error)
				}
			}
		}
	}
	
	static func signPackageFile(
		_ app: AppInfoPresentable,
		using options: Options,
		icon: UIImage?,
		certificate: CertificatePair?,
		completion: @escaping (Error?) -> Void
	) {
		Task.detached {
			let handler = SigningHandler(app: app, options: options)
			handler.appCertificate = certificate
			handler.appIcon = icon
			
			do {
				try await handler.copy()
				try await handler.modify()
				try? await handler.clean()
				await MainActor.run {
					completion(nil)
				}
			} catch {
				try? await handler.clean()
				await MainActor.run {
					completion(error)
				}
			}
		}
	}
	
	static func signPackageFileWithLogs(
		_ app: AppInfoPresentable,
		using options: Options,
		icon: UIImage?,
		certificate: CertificatePair?,
		logManager: SigningLogManager,
		completion: @escaping (Error?, URL?, String?) -> Void
	) {
		Task.detached {
			let handler = SigningHandler(app: app, options: options, logManager: logManager)
			handler.appCertificate = certificate
			handler.appIcon = icon
			
			do {
				// 复制文件
				logManager.addLog("复制文件: \(app.name ?? "Unknown")")
				try await handler.copy()
				
				// 修改应用
				logManager.addLog("读取证书信息: \(certificate?.nickname ?? "Unknown Certificate")")
				if options.minimumAppRequirement != .default {
					logManager.addLog("修改版本限制为: iOS \(options.minimumAppRequirement.rawValue)")
				}
				logManager.addLog("移除设备限制")
				
				// 开始签名应用（.app格式）
				let appName = app.name ?? "Unknown"
				logManager.addLog("开始签名应用...")
				
				try await handler.modify()
				
				// 移动应用到最终位置
				logManager.addLog("移动已签名应用到库...")
				try await handler.move()
				
				// 添加到数据库
				logManager.addLog("添加到数据库...")
				try await handler.addToDatabase()
				
				logManager.addLog("签名成功")
				logManager.addLog("✅ 签名后UUID: \(handler.uuid)")
				
				try? await handler.clean()
				await MainActor.run {
					completion(nil, nil, handler.uuid)
				}
			} catch {
				try? await handler.clean()
				await MainActor.run {
					completion(error, nil, nil)
				}
			}
		}
	}
	
	static func handleCertificateFiles(
		p12URL: URL,
		provisionURL: URL,
		p12Password: String,
		certificateName: String = "",
		completion: @escaping (Error?) -> Void
	) {
		print("🔍 handleCertificateFiles: Starting certificate processing...")
		print("🔍 handleCertificateFiles: P12 URL: \(p12URL)")
		print("🔍 handleCertificateFiles: Provision URL: \(provisionURL)")
		print("🔍 handleCertificateFiles: Certificate Name: \(certificateName)")
		
		Task.detached {
			let handler = CertificateFileHandler(
				key: p12URL,
				provision: provisionURL,
				password: p12Password,
				nickname: certificateName.isEmpty ? nil : certificateName
			)
			
			do {
				print("🔍 handleCertificateFiles: Copying certificate files...")
				try await handler.copy()
				print("🔍 handleCertificateFiles: Adding to database...")
				try await handler.addToDatabase()
				print("✅ handleCertificateFiles: Certificate processing completed successfully")
				await MainActor.run {
					completion(nil)
				}
			} catch {
				print("❌ handleCertificateFiles: Certificate processing failed: \(error)")
				await MainActor.run {
					completion(error)
				}
			}
		}
	}
	
	static func checkPasswordForCertificate(
		for key: URL,
		with password: String,
		using provision: URL
	) -> Bool {
		// 添加调试日志
		print("🔍 checkPasswordForCertificate: P12 file: \(key.path)")
		print("🔍 checkPasswordForCertificate: Password length: \(password.count)")
		print("🔍 checkPasswordForCertificate: Password empty: \(password.isEmpty)")
		
		// 使用严格的密码验证，不进行回退
		let result = p12_password_check_strict(key.path, password)
		print("🔍 checkPasswordForCertificate: Result: \(result)")
		
		return result
	}
	
	static func movePairing(_ url: URL) {
		let fileManager = FileManager.default
		let dest = URL.documentsDirectory.appendingPathComponent("pairingFile.plist")
		
		try? fileManager.removeFileIfNeeded(at: dest)
		
		try? fileManager.copyItem(at: url, to: dest)
		
		HeartbeatManager.shared.start(true)
	}
	
	static func downloadSSLCertificates(
		from urlString: String,
		completion: @escaping (Bool) -> Void
	) {
		let generator = UINotificationFeedbackGenerator()
		generator.prepare()
		
		// 使用自定义URLSession配置，设置较短的超时时间
		guard let url = URL(string: urlString) else {
			completion(false)
			return
		}
		
		var request = URLRequest(url: url)
		request.timeoutInterval = 10 // 10秒超时
		
		URLSession.shared.dataTask(with: request) { data, response, error in
			if let error = error {
				print("❌ [SSL] 下载失败: \(error.localizedDescription)")
				completion(false)
				return
			}
			
			guard let data = data else {
				print("❌ [SSL] 无数据返回")
				completion(false)
				return
			}
			
			do {
				let pack = try JSONDecoder().decode(ServerView.ServerPackModel.self, from: data)
				try FileManager.forceWrite(content: pack.key, to: "server.pem")
				try FileManager.forceWrite(content: pack.cert, to: "server.crt")
				try FileManager.forceWrite(content: pack.info.domains.commonName, to: "commonName.txt")
				generator.notificationOccurred(.success)
				completion(true)
			} catch {
				print("❌ [SSL] 解析失败: \(error.localizedDescription)")
				completion(false)
			}
		}.resume()
	}
	
	static func handleSource(
		_ urlString: String,
		competion: @escaping () -> Void
	) {
		guard let baseURL = URL(string: urlString) else { return }
		// 统一为添加源时的请求追加 udid 参数
		let url: URL = {
			// 使用统一的 UDID 管理器获取设备 UDID
			let udid = UDIDManager.shared.getDeviceUDID()
			guard !udid.isEmpty,
			      var comps = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
				return baseURL
			}
			var items = comps.queryItems ?? []
			let hasUDID = items.contains { $0.name.lowercased() == "udid" }
			if !hasUDID {
				items.append(URLQueryItem(name: "udid", value: udid))
				comps.queryItems = items
			}
			return comps.url ?? baseURL
		}()
		
		// 规范化：用于 identifier 和存储的 sourceURL（去除易变参数，如 udid、token、ts）
		func normalizedURL(from input: URL) -> URL {
			guard var comps = URLComponents(url: input, resolvingAgainstBaseURL: false) else { return input }
			let volatileKeys: Set<String> = ["udid", "token", "ts", "t", "_", "nonce"]
			let filtered = (comps.queryItems ?? []).filter { !volatileKeys.contains($0.name.lowercased()) }
			comps.queryItems = filtered.isEmpty ? nil : filtered
			return comps.url ?? input
		}
		let normURL = normalizedURL(from: baseURL)
		
		NBFetchService().fetch<ASRepository>(from: url) { (result: Result<ASRepository, Error>) in
			switch result {
			case .success(var data):
				// 记录来源 URL，避免 UI 混淆
				data.sourceURL = normURL
				// 名称回退：若缺失则用域名
				if (data.name == nil || data.name?.isEmpty == true) {
					data.name = normURL.host ?? "Unknown"
				}
				// 标识：优先使用仓库提供的 id，否则使用规范化 URL
				let id = (data.id?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false)
					? data.id!
					: normURL.absoluteString
				
				if !Storage.shared.sourceExists(id) {
					// 存储时使用规范化 URL，避免将含 udid 的 URL 写入数据库
					Storage.shared.addSource(normURL, repository: data, id: id) { _ in
						competion()
					}
				} else {
					DispatchQueue.main.async {
						UIAlertController.showAlertWithOk(title: .localized("Error"), message: .localized("Repository already added."))
					}
				}
			case .failure(let error):
				DispatchQueue.main.async {
					UIAlertController.showAlertWithOk(title: .localized("Error"), message: error.localizedDescription)
				}
			}
		}
	}
	
	static func exportCertificateAndOpenUrl(using template: String) {
		// Helper that performs the export for a given certificate
		func performExport(for certificate: CertificatePair) {
			guard
				let certificateKeyFile = Storage.shared.getFile(.certificate, from: certificate),
				let certificateKeyFileData = try? Data(contentsOf: certificateKeyFile)
			else {
				return
			}
			
			let base64encodedCert = certificateKeyFileData.base64EncodedString()
			
			var allowedQueryParamAndKey = NSCharacterSet.urlQueryAllowed
			allowedQueryParamAndKey.remove(charactersIn: ";/?:@&=+$, ")
			
			guard let encodedCert = base64encodedCert.addingPercentEncoding(withAllowedCharacters: allowedQueryParamAndKey) else {
				return
			}
			
			let urlStr = template
				.replacingOccurrences(of: "$(BASE64_CERT)", with: encodedCert)
				.replacingOccurrences(of: "$(PASSWORD)", with: certificate.password ?? "")
			
			guard let callbackUrl = URL(string: urlStr) else {
				return
			}
			
			UIApplication.shared.open(callbackUrl)
		}
		
		let certificates = Storage.shared.getAllCertificates()
		guard !certificates.isEmpty else { return }
		
		DispatchQueue.main.async {
			var selectionActions: [UIAlertAction] = []
			
			for cert in certificates {
				var title: String
				let decoded = Storage.shared.getProvisionFileDecoded(for: cert)
				
				title = cert.nickname ?? decoded?.Name ?? .localized("Unknown")
				
				if let getTaskAllow = decoded?.Entitlements?["get-task-allow"]?.value as? Bool, getTaskAllow == true {
					title = "🐞 \(title)"
				}
				
				let selectAction = UIAlertAction(title: title, style: .default) { _ in
					performExport(for: cert)
				}
				selectionActions.append(selectAction)
			}
			
			UIAlertController.showAlertWithCancel(
				title: .localized("Export Certificate"),
				message: .localized("Do you want to export your certificate to an external app? That app will be able to sign apps using your certificate."),
				style: .alert,
				actions: selectionActions
			)
		}
	}
}
