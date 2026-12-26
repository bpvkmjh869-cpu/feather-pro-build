//
//  CertRedeemView.swift
//  Feather
//
//  秒签证书页：获取卡密 / 兑换证书（输入卡密直接在秒签内兑换并导入证书）
//

import SwiftUI
import UIKit
import Foundation
import Zip

// MARK: - 兑换服务

@MainActor
final class CertRedeemService: ObservableObject {
	static let shared = CertRedeemService()

	@Published var isLoading: Bool = false
	@Published var statusText: String = ""
	@Published var errorText: String? = nil
	@Published var importedName: String? = nil

	func reset() {
		isLoading = false
		statusText = ""
		errorText = nil
		importedName = nil
	}

	private struct RedeemPayload {
		let fileURL: URL
		let fileName: String
		let password: String
		let certName: String
	}

	// MARK: 主流程

	func redeem(code rawCode: String) async {
		let code = rawCode.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
		guard !code.isEmpty else {
			errorText = "请输入卡密"
			return
		}
		guard !isLoading else { return }

		isLoading = true
		errorText = nil
		importedName = nil
		statusText = "正在校验卡密…"

		do {
			let payload = try await _requestRedeem(code: code)
			statusText = "正在下载证书…"
			let localFile = try await _download(payload.fileURL, suggestedName: payload.fileName)

			statusText = "正在导入证书…"
			let name = try await _importCertificate(
				fileURL: localFile,
				fallbackPassword: payload.password,
				certName: payload.certName
			)
			importedName = name
			statusText = "证书已导入"
		} catch {
			errorText = error.localizedDescription
			statusText = ""
		}
		isLoading = false
	}

	// MARK: 兑换请求

	private func _requestRedeem(code: String) async throws -> RedeemPayload {
		guard let url = URL(string: APIConfig.redeemAPI) else {
			throw _error("兑换接口地址无效")
		}
		let udid = UDIDManager.shared.getDeviceUDID()
		guard !udid.isEmpty else {
			throw _error("未获取到设备 UDID，请稍后重试")
		}

		let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"

		var request = URLRequest(url: url)
		request.httpMethod = "POST"
		request.timeoutInterval = 30
		request.setValue("application/json", forHTTPHeaderField: "Content-Type")
		request.setValue("秒签/\(version)", forHTTPHeaderField: "User-Agent")

		let body: [String: Any] = [
			"code": code,
			"kami": code,
			"udid": udid,
			"platform": "ios",
			"version": version,
			"device": UIDevice.current.model,
			"system": UIDevice.current.systemVersion,
			"ts": Int(Date().timeIntervalSince1970)
		]
		request.httpBody = try? JSONSerialization.data(withJSONObject: body)

		let (data, response) = try await URLSession.shared.data(for: request)
		guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
			throw _error("服务器响应异常，请稍后重试")
		}
		guard let root = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
			throw _error("服务器返回数据无法解析")
		}

		let ok = (root["ok"] as? Bool) ?? (root["success"] as? Bool) ?? false
		let dataDict = (root["data"] as? [String: Any]) ?? root
		guard ok else {
			let message = (root["message"] as? String)
				?? (root["msg"] as? String)
				?? (dataDict["message"] as? String)
				?? "卡密兑换失败"
			throw _error(message)
		}

		var path: String?
		for key in ["pack_url", "cert_url", "url", "p12_url", "download_url"] {
			if let value = dataDict[key] as? String, !value.isEmpty {
				path = value
				break
			}
		}
		guard var pathValue = path else {
			throw _error("兑换成功但未返回证书下载地址")
		}
		if pathValue.hasPrefix("/") {
			pathValue = APIConfig.baseURL + pathValue
		}
		guard let absoluteURL = URL(string: pathValue) else {
			throw _error("证书下载地址无效")
		}

		var password = ""
		for key in ["p12_password", "p12Password", "password", "cert_password"] {
			if let value = dataDict[key] as? String, !value.isEmpty {
				password = value
				break
			}
			if let value = dataDict[key] as? NSNumber {
				password = value.stringValue
				break
			}
		}

		let certName = (dataDict["cert_name"] as? String) ?? (dataDict["name"] as? String) ?? "兑换证书"
		let fileName = absoluteURL.lastPathComponent.isEmpty ? "certificate.zip" : absoluteURL.lastPathComponent

		return RedeemPayload(fileURL: absoluteURL, fileName: fileName, password: password, certName: certName)
	}

	// MARK: 下载证书包

	private func _download(_ url: URL, suggestedName: String) async throws -> URL {
		var request = URLRequest(url: url)
		request.timeoutInterval = 120
		let (data, _) = try await URLSession.shared.data(for: request)
		guard !data.isEmpty else {
			throw _error("证书文件下载失败")
		}
		let dir = FileManager.default.temporaryDirectory
			.appendingPathComponent("mq_redeem_\(UUID().uuidString)", isDirectory: true)
		try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
		let fileURL = dir.appendingPathComponent(suggestedName)
		try data.write(to: fileURL)
		return fileURL
	}

	// MARK: 导入证书

	private func _importCertificate(fileURL: URL, fallbackPassword: String, certName: String) async throws -> String {
		var p12URL: URL
		var provisionURL: URL?
		var password = fallbackPassword

		let header = _readHeader(fileURL)
		if header == "PK" {
			let dest = fileURL.deletingLastPathComponent().appendingPathComponent("unpacked", isDirectory: true)
			try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
			try Zip.unzipFile(fileURL, destination: dest, overwrite: true, password: nil)

			guard let p12 = _findFile(in: dest, extensions: ["p12"]) else {
				throw _error("证书包内未找到 p12 证书")
			}
			p12URL = p12
			provisionURL = _findFile(in: dest, extensions: ["mobileprovision"])

			if password.isEmpty, let passwordFile = _findFile(in: dest, extensions: ["txt"]) {
				password = (try? String(contentsOf: passwordFile, encoding: .utf8))?
					.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
			}
		} else {
			p12URL = fileURL
		}

		guard let provision = provisionURL else {
			throw _error("证书包内缺少描述文件（mobileprovision），无法导入")
		}

		try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
			FR.handleCertificateFiles(
				p12URL: p12URL,
				provisionURL: provision,
				p12Password: password,
				certificateName: certName
			) { error in
				if let error = error {
					continuation.resume(throwing: error)
				} else {
					continuation.resume()
				}
			}
		}

		return certName
	}

	private func _readHeader(_ url: URL) -> String {
		guard let handle = try? FileHandle(forReadingFrom: url) else { return "" }
		defer { try? handle.close() }
		let data = handle.readData(ofLength: 2)
		return String(data: data, encoding: .ascii) ?? ""
	}

	private func _findFile(in directory: URL, extensions: [String]) -> URL? {
		guard let enumerator = FileManager.default.enumerator(
			at: directory,
			includingPropertiesForKeys: [.isRegularFileKey],
			options: [.skipsHiddenFiles]
		) else { return nil }

		for case let fileURL as URL in enumerator {
			if extensions.contains(fileURL.pathExtension.lowercased()) {
				return fileURL
			}
		}
		return nil
	}

	private func _error(_ message: String) -> NSError {
		NSError(domain: "CertRedeem", code: -1, userInfo: [NSLocalizedDescriptionKey: message])
	}
}

// MARK: - 兑换证书页

struct CertRedeemView: View {
	@Environment(\.dismiss) private var dismiss
	@ObservedObject private var service = CertRedeemService.shared
	@State private var code: String = ""

	private let buyURL = URL(string: "https://www.kayougou.com/shop/M4AR8VDB/xcvbu2")!
	private let siteURL = URL(string: "https://p12zs.com")!

	var body: some View {
		NavigationView {
			Form {
				Section {
					TextField("请输入卡密", text: $code)
						.textInputAutocapitalization(.characters)
						.autocorrectionDisabled(true)
						.font(.system(.body, design: .monospaced))
				} header: {
					Text("卡密")
				} footer: {
					Text("卡密由 p12zs.com 后台生成，兑换成功后证书会自动下载并导入到本机证书列表。")
				}

				Section {
					Button {
						Task { await service.redeem(code: code) }
					} label: {
						HStack {
							Spacer()
							if service.isLoading {
								ProgressView().padding(.trailing, 6)
							}
							Text(service.isLoading ? "正在兑换…" : "兑换并导入证书")
								.fontWeight(.semibold)
							Spacer()
						}
					}
					.disabled(service.isLoading || code.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
				} footer: {
					if let imported = service.importedName {
						Text("已导入证书：\(imported)").foregroundColor(.green)
					} else if let error = service.errorText {
						Text(error).foregroundColor(.red)
					} else if !service.statusText.isEmpty {
						Text(service.statusText)
					}
				}

				Section {
					Button("去获取卡密") {
						UIApplication.shared.open(buyURL)
					}
					Button("打开 p12zs.com 证书站") {
						UIApplication.shared.open(siteURL)
					}
				}
			}
			.navigationTitle("兑换证书")
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				ToolbarItem(placement: .cancellationAction) {
					Button("关闭") {
						service.reset()
						dismiss()
					}
				}
			}
		}
	}
}
