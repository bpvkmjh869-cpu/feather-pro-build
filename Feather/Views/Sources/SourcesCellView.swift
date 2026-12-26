//
//  SourcesCellView.swift
//  Feather
//
//  Created by samara on 1.05.2025.
//

import SwiftUI
import NimbleViews
import NukeUI

// MARK: - View
struct SourcesCellView: View {
	@Environment(\.horizontalSizeClass) private var horizontalSizeClass
	
	var source: AltSource
	
	// MARK: Body
	var body: some View {
		let isRegular = horizontalSizeClass != .compact
		
		FRIconCellView(
			title: _getSourceTitle(source),
			subtitle: source.sourceURL?.absoluteString ?? "",
			iconUrl: source.iconURL
		)
		.padding(isRegular ? 12 : 0)
		.background(
			isRegular
			? RoundedRectangle(cornerRadius: 18, style: .continuous)
				.fill(Color(.quaternarySystemFill))
			: nil
		)
		.swipeActions {
			_actions(for: source)
			_contextActions(for: source)
		}
		.contextMenu {
			_contextActions(for: source)
			Divider()
			_actions(for: source)
		}
	}
}

// MARK: - Extension: View
extension SourcesCellView {
	@ViewBuilder
	private func _actions(for source: AltSource) -> some View {
		// 检查是否为强制推荐源
		if !_isForceRecommendedSource(source) {
			Button(.localized("Delete"), systemImage: "trash", role: .destructive) {
				Storage.shared.deleteSource(for: source)
			}
		}
	}
	
	/// 检查是否为强制推荐源
	private func _isForceRecommendedSource(_ source: AltSource) -> Bool {
		guard let sourceURL = source.sourceURL?.absoluteString else { return false }
		return UserDefaults.standard.bool(forKey: "force_recommended_source_\(sourceURL)")
	}
	
	/// 获取源标题（为强制推荐源添加标识）
	private func _getSourceTitle(_ source: AltSource) -> String {
		let baseTitle = source.name ?? .localized("Unknown")
		if _isForceRecommendedSource(source) {
			return "🔒 \(baseTitle)"
		}
		return baseTitle
	}
	
	@ViewBuilder
	private func _contextActions(for source: AltSource) -> some View {
		Button(.localized("Copy"), systemImage: "doc.on.clipboard") {
			UIPasteboard.general.string = source.sourceURL?.absoluteString
		}
	}
}
