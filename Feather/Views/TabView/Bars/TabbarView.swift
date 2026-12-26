//
//  TabbarView.swift
//  feather
//
//  Created by samara on 23.03.2025.
//

import SwiftUI

struct TabbarView: View {
	@State private var selectedTab: TabEnum = .files

	var body: some View {
		TabView(selection: $selectedTab) {
			ForEach(TabEnum.defaultTabs, id: \.hashValue) { tab in
				TabEnum.view(for: tab)
					.tabItem {
						Label(tab.title, systemImage: tab.icon)
					}
					.tag(tab)
			}
		}
		.onChange(of: selectedTab) { newTab in
			// 当用户切换 tab 时，清除安装状态
			print("🔄 TabbarView: 用户切换到 \(newTab.title) 页面，清除安装状态")
			NotificationCenter.default.post(name: Notification.Name("Feather.clearInstallState"), object: nil)
		}
		.onReceive(NotificationCenter.default.publisher(for: Notification.Name("Feather.exitToApp"))) { _ in
			// 收到退出通知，切换到应用页面
			print("🔄 TabbarView: 收到退出通知，切换到应用页面")
			selectedTab = .library
		}
	}
}
