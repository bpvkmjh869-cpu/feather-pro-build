//
//  SourceAppsCellView.swift
//  Feather
//
//  Created by samara on 3.05.2025.
//

import SwiftUI
import AltSourceKit
import NimbleViews
import Combine
import NukeUI

// thats a whole pharaghraph of codes
struct SourceAppsCellView: View {
	@AppStorage("Feather.storeCellAppearance") private var _storeCellAppearance: Int = 0
	
	var source: ASRepository
	var app: ASRepository.App
	var onShowUnlockSheet: ((ASRepository.App, ASRepository) -> Void)?
	
	var body: some View {
		print("🔍 SourceAppsCellView: 渲染应用 \(app.currentName ?? "未知")")
		
		return ZStack {
			VStack {
				HStack(spacing: 2) {
					FRIconCellView(
						title: app.currentName,
						subtitle: Self.appDescription(app: app),
						iconUrl: app.iconURL
					)
					.overlay(alignment: .bottomLeading) {
						if let iconURL = source.currentIconURL {
							LazyImage(url: iconURL) { state in
								if let image = state.image {
									image
										.appIconStyle(size: 20, isCircle: true, background: Color(uiColor: .secondarySystemBackground))
										.offset(x: 41, y: 4)
								}
							}
						}
					}
					DownloadButtonView(
						app: app, 
						source: source, 
						onShowUnlockSheet: {
							print("🔍 SourceAppsCellView: 下载按钮解锁回调被触发")
							onShowUnlockSheet?(app, source)
						}
					)
				}
				
				if
					_storeCellAppearance != 0,
					let desc = app.currentDescription
				{
					Text(desc)
						.frame(maxWidth: .infinity, alignment: .leading)
						.font(.subheadline)
						.foregroundStyle(.secondary)
						.padding(.top, 2)
				}
			}
			
			// 弹窗现在由父视图管理，这里不再需要
		}
	}
	
	static func appDescription(app: ASRepository.App) -> String {
		let optionalComponents: [String?] = [
			app.currentVersion,
			app.currentDescription ?? .localized("An awesome application")
		]
		
		let components: [String] = optionalComponents.compactMap { value in
			guard
				let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
				!trimmed.isEmpty
			else {
				return nil
			}
			
			return trimmed
		}
		
		return components.joined(separator: " • ")
	}
	
	// 解锁相关方法已移至父视图 SourceAppsView
}
