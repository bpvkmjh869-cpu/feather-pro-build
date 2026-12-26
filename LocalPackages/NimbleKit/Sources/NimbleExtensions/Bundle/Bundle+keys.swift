//
//  Bundle+versions.swift
//  Loader
//
//  Created by samara on 18.03.2025.
//

import Foundation.NSBundle

extension Bundle {
	/// Get the name of the app
	public var name: String {
		if let displayName = object(forInfoDictionaryKey: "CFBundleDisplayName") as? String {
			return displayName
		}
		if let name = object(forInfoDictionaryKey: "CFBundleName") as? String {
			return name
		}
		return object(forInfoDictionaryKey: "CFBundleExecutable") as? String ?? ""
	}
	
	/// Get the executable name of the app
	public var exec: String {
		return object(forInfoDictionaryKey: "CFBundleExecutable") as? String ?? ""
	}
	
	/// Get the "short" version of the app
	public var version: String {
		if let version = object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
			return version
		}
		
		return object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
	}
	
	/// Get the icon of the app
	public var iconFileName: String? {
		// 首先检查CFBundleIcons配置
		if
			let icons = object(forInfoDictionaryKey: "CFBundleIcons") as? [String: Any],
			let primary = icons["CFBundlePrimaryIcon"] as? [String: Any]
		{
			// 优先使用CFBundleIconFiles
			if let files = primary["CFBundleIconFiles"] as? [String],
			   let name = files.last {
				return name
			}
			
			// 如果没有CFBundleIconFiles，使用CFBundleIconName
			if let iconName = primary["CFBundleIconName"] as? String {
				return iconName
			}
		}
		
		// 检查iPad专用图标配置
		if
			let iPadIcons = object(forInfoDictionaryKey: "CFBundleIcons~ipad") as? [String: Any],
			let primary = iPadIcons["CFBundlePrimaryIcon"] as? [String: Any]
		{
			if let files = primary["CFBundleIconFiles"] as? [String],
			   let name = files.last {
				return name
			}
			
			if let iconName = primary["CFBundleIconName"] as? String {
				return iconName
			}
		}
		
		// 检查其他图标配置
		if
			let iconFiles = object(forInfoDictionaryKey: "CFBundleIconFiles") as? [String],
			let name = iconFiles.last ?? iconFiles.first
		{
			return name
		}
		
		if
			let iPhoneIconFiles = object(forInfoDictionaryKey: "CFBundleIconFiles~iphone") as? [String],
			let name = iPhoneIconFiles.last ?? iPhoneIconFiles.first
		{
			return name
		}
		
		if
			let iPadIconFiles = object(forInfoDictionaryKey: "CFBundleIconFiles~ipad") as? [String],
			let name = iPadIconFiles.last ?? iPadIconFiles.first
		{
			return name
		}
		
		if let iconFile = object(forInfoDictionaryKey: "CFBundleIconFile") as? String {
			return iconFile
		}
		
		return nil
	}
}
