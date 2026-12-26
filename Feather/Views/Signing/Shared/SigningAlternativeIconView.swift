//
//  SigningAppAlternativeIconView.swift
//  Feather
//
//  Created by samara on 18.04.2025.
//

import SwiftUI
import NimbleViews

// MARK: - View
struct SigningAlternativeIconView: View {
	@Environment(\.dismiss) var dismiss
	
	@State private var _alternateIcons: [(name: String, path: String)] = []
	
	var app: AppInfoPresentable
	@Binding var appIcon: UIImage?
	@Binding var isModifing: Bool
	
	// MARK: Body
	var body: some View {
		NBNavigationView(.localized("Alternative Icons"), displayMode: .inline) {
			List {
				if !_alternateIcons.isEmpty {
					ForEach(_alternateIcons, id: \.name) { icon in
						Button {
							appIcon = _iconUrl(icon.path)
							dismiss()
						} label: {
							_icon(icon)
						}
						.disabled(!isModifing)
					}
				} else {
					Text(.localized("No Icons Found."))
						.font(.footnote)
						.foregroundColor(.disabled())
				}
			}
			.onAppear(perform: _loadAlternateIcons)
			.toolbar {
				if isModifing {
					NBToolbarButton(role: .close)
				}
			}
		}
	}
	
	/// 从Assets.car获取所有图标（异步版本）
	private func getAllIconsFromAssetsCar() -> [(name: String, path: String)] {
		guard let appDirectory = Storage.shared.getAppDirectory(for: app) else { return [] }
		
		let assetsCarPath = appDirectory.appendingPathComponent("Assets.car")
		guard FileManager.default.fileExists(atPath: assetsCarPath.path) else { return [] }
		
		// 使用缓存避免重复解析
		let images = AssetsCarParser.getAllImages(from: assetsCarPath)
		var icons: [(name: String, path: String)] = []
		
		for (index, image) in images.enumerated() {
			let size = image.size
			let name = "\(Int(size.width))x\(Int(size.height))"
			let path = "Assets.car_\(index)"
			icons.append((name: name, path: path))
		}
		
		return icons
	}
}

// MARK: - Extension: View
extension SigningAlternativeIconView {
	@ViewBuilder
	private func _icon(_ icon: (name: String, path: String)) -> some View {
		HStack(spacing: 12) {
			if let image = _iconUrl(icon.path) {
				Image(uiImage: image)
					.appIconStyle(size: 32)
			}
			
			Text(icon.name)
				.font(.headline)
				.foregroundColor(.primary)
		}
		.padding(.vertical, 4)
	}
	
	
	private func _iconUrl(_ path: String) -> UIImage? {
		guard let appDirectory = Storage.shared.getAppDirectory(for: app) else {
			return nil
		}
		
		// 如果是从Assets.car提取的图标
		if path.hasPrefix("Assets.car_") {
			let assetsCarPath = appDirectory.appendingPathComponent("Assets.car")
			let images = AssetsCarParser.getAllImages(from: assetsCarPath)
			let indexString = String(path.dropFirst("Assets.car_".count))
			if let index = Int(indexString), index < images.count {
				return images[index].resizeToSquare()
			}
			return nil
		}
		
		// 普通文件路径
		return UIImage(contentsOfFile: appDirectory.appendingPathComponent(path).relativePath)?.resizeToSquare()
	}
	
	private func _loadAlternateIcons() {
		// 首先尝试从Info.plist加载备用图标
		guard let appDirectory = Storage.shared.getAppDirectory(for: app) else { return }
		
		let infoPlistPath = appDirectory.appendingPathComponent("Info.plist")
		if let infoPlist = NSDictionary(contentsOf: infoPlistPath),
		   let iconDict = infoPlist["CFBundleIcons"] as? [String: Any],
		   let alternateIconsDict = iconDict["CFBundleAlternateIcons"] as? [String: [String: Any]] {
			
			_alternateIcons = alternateIconsDict.compactMap { (name, details) in
				if let files = details["CFBundleIconFiles"] as? [String], let path = files.first {
					return (name, path)
				}
				return nil
			}
		}
		
        // 如果没有找到备用图标，使用Assets.car解析器获取所有图标
        if _alternateIcons.isEmpty {
            _alternateIcons = getAllIconsFromAssetsCar()
        }
	}
}
