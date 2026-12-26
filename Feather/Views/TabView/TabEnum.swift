//
//  TabEnum.swift
//  feather
//
//  Created by samara on 22.03.2025.
//

import SwiftUI
import NimbleViews
import UIKit

enum TabEnum: String, CaseIterable, Hashable {
	case files
	case library
	case appstore
	case downloads
	case settings
	case certificates
	
	var title: String {
		switch self {
		case .files:     	return "文件"
		case .library: 		return "应用"
		case .appstore: 	return "AppStore"
		case .downloads: 	return "下载"
		case .settings: 	return "设置"
		case .certificates:	return "证书"
		}
	}
	
	var icon: String {
		switch self {
		case .files: 		return "folder"
		case .library: 		return "square.grid.2x2"
		case .appstore:
			if UIImage(systemName: "appstore") != nil { return "appstore" }
			if UIImage(systemName: "a.square") != nil { return "a.square" }
			if UIImage(systemName: "a.circle") != nil { return "a.circle" }
			return "bag"
		case .downloads:
			if UIImage(systemName: "tray.and.arrow.down") != nil { return "tray.and.arrow.down" }
			return "arrow.down.circle"
		case .settings: 	return "gearshape.2"
		case .certificates: return "bag"
		}
	}
	
	@ViewBuilder
	static func view(for tab: TabEnum) -> some View {
		switch tab {
		case .files: FilesView()
		case .library: LibraryView()
		case .appstore: AppStoreDownloadView()
		case .downloads: DownloadsView()
		case .settings: SettingsView()
		case .certificates: NBNavigationView("") { CertificatesView(embedded: true) }
		}
	}
	
	static var defaultTabs: [TabEnum] {
		return [
			.files,
			.library,
			.certificates,
			.downloads,
			.settings
		]
	}
	
	static var customizableTabs: [TabEnum] {
		return [
			.certificates
		]
	}
}
