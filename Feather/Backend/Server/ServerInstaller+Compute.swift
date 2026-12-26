//
//  Server+Compute.swift
//  feather
//
//  Created by samara on 22.08.2024.
//  Copyright © 2024 Lakr Aream. All Rights Reserved.
//  ORIGINALLY LICENSED UNDER GPL-3.0, MODIFIED FOR USE FOR FEATHER
//

import Foundation
import UIKit.UIGraphicsImageRenderer

extension ServerInstaller {
	/// 本地安装服务器统一使用明文 HTTP。
	/// 原因：自签 HTTPS 会被 SFSafariViewController / itms-services 直接拒绝
	/// （表现为「Safari 浏览器打不开该页面，因为无法与服务器建立安全的连接」）。
	/// 清单、payload、承载页面、图标全部走同一 scheme，避免混合内容被拦截。
	var serverScheme: String { "http" }
	
	var plistEndpoint: URL {
		var comps = URLComponents()
		comps.scheme = self.serverScheme
		comps.host = sni()
		comps.path = "/\(id).plist"
		comps.port = port
		
		let url = comps.url!
		print("📄 [ServerInstaller] 生成plist URL:")
		print("   - 协议: \(comps.scheme!)")
		print("   - 主机: \(comps.host!)")
		print("   - 端口: \(comps.port!)")
		print("   - 路径: \(comps.path)")
		print("   - 完整URL: \(url.absoluteString)")
		
		return url
	}

	var payloadEndpoint: URL {
		var comps = URLComponents()
		comps.scheme = self.serverScheme
		comps.host = sni()
		comps.path = "/\(id).ipa"
		comps.port = port
		
		let url = comps.url!
		print("📦 [ServerInstaller] 生成payload URL:")
		print("   - 协议: \(comps.scheme!)")
		print("   - 主机: \(comps.host!)")
		print("   - 端口: \(comps.port!)")
		print("   - 路径: \(comps.path)")
		print("   - 完整URL: \(url.absoluteString)")
		
		return url
	}
	
	var pageEndpoint: URL {
		var comps = URLComponents()
		comps.scheme = self.serverScheme
		comps.host = sni()
		comps.path = "/install"
		comps.port = port
		
		let url = comps.url!
		print("🌐 [ServerInstaller] 生成页面URL:")
		print("   - 协议: \(comps.scheme!)")
		print("   - 主机: \(comps.host!)")
		print("   - 端口: \(comps.port!)")
		print("   - 路径: \(comps.path)")
		print("   - 完整URL: \(url.absoluteString)")
		
		return url
	}
	
	var externalServerLink: String {
		let baseUrl = "https://plist.iosr.cn/genPlist?bundleid=\(app.identifier!)&name=\(app.name!)&version=\(app.version!)&fetchurl=\(self.payloadEndpoint.absoluteString)"
		let encodedBaseUrl = baseUrl.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed)!
		let finalEncodedUrl = encodedBaseUrl.addingPercentEncoding(withAllowedCharacters: .alphanumerics)!
		
		return finalEncodedUrl
	}

	var iTunesLink: String {
		_iTunesLink(with: plistEndpoint.absoluteString)
	}
	
	var iTunesLinkExternal: String {
		_iTunesLink(with: externalServerLink)
	}
	
	private func _iTunesLink(with url: String) -> String {
		return "itms-services://?action=download-manifest&url=\(url)"
	}

	var displayImageSmallEndpoint: URL {
		var comps = URLComponents()
		comps.scheme = self.serverScheme
		comps.host = sni()
		comps.path = "/app57x57.png"
		comps.port = port
		return comps.url!
	}

	var displayImageLargeEndpoint: URL {
		var comps = URLComponents()
		comps.scheme = self.serverScheme
		comps.host = sni()
		comps.path = "/app512x512.png"
		comps.port = port
		return comps.url!
	}
	
	var displayImageSmallData: Data {
		_getAppIconData(size: 57)
	}
	
	var displayImageLargeData: Data {
		_getAppIconData(size: 512)
	}
	
	private func _getAppIconData(size: CGFloat) -> Data {
		// 首先尝试获取真实的应用图标
		if let appIcon = IconFinder.findAppIconComplete(for: app) {
			print("📱 [ServerInstaller] 使用真实应用图标，尺寸: \(size)")
			// 调整图标尺寸
			let renderer = UIGraphicsImageRenderer(size: .init(width: size, height: size))
			let resizedIcon = renderer.image { _ in
				appIcon.draw(in: CGRect(x: 0, y: 0, width: size, height: size))
			}
			return resizedIcon.pngData() ?? _createFallbackIcon(size)
		}
		
		// 如果无法获取真实图标，使用备用图标
		print("⚠️ [ServerInstaller] 无法获取真实应用图标，使用备用图标，尺寸: \(size)")
		return _createFallbackIcon(size)
	}
	
	private func _createFallbackIcon(_ r: CGFloat) -> Data {
		let renderer = UIGraphicsImageRenderer(size: .init(width: r, height: r))
		let image = renderer.image { ctx in
			UIColor.tintColor.setFill()
			ctx.fill(.init(x: 0, y: 0, width: r, height: r))
		}
		return image.pngData()!
	}

	var html: String {
		"""
		<html style="background-color: black;">
		<script type="text/javascript">window.location="\(iTunesLinkExternal)"</script>
		</html>
		"""
	}

	var installManifest: [String: Any] {[
		"items": [[
			"assets": [
				[
					"kind": "software-package",
					"url": payloadEndpoint.absoluteString,
				],
				[
					"kind": "display-image",
					"url": displayImageSmallEndpoint.absoluteString,
				],
				[
					"kind": "full-size-image",
					"url": displayImageLargeEndpoint.absoluteString,
				],
			],
			"metadata": [
				"bundle-identifier": app.identifier,
				"bundle-version": app.version,
				"kind": "software",
				"title": app.name,
			],
		],],
	]}

	var installManifestData: Data {
		(try? PropertyListSerialization.data(
			fromPropertyList: installManifest,
			format: .xml,
			options: .zero
		)) ?? .init()
	}
}
