//
//  DownloadButtonView.swift
//  Feather
//
//  Created by samsam on 7/25/25.
//

import SwiftUI
import Combine
import AltSourceKit
import NimbleViews
import Foundation
import UIKit

struct DownloadButtonView: View {
	let app: ASRepository.App
	let source: ASRepository?
	var onShowUnlockSheet: (() -> Void)?
	@ObservedObject private var downloadManager = DownloadManager.shared

	@State private var downloadProgress: Double = 0
	@State private var cancellable: AnyCancellable?
	@State private var isDownloadingPaidApp = false

	var body: some View {
		ZStack {
			// 主要内容
			if let currentDownload = downloadManager.getDownload(by: app.currentUniqueId) {
				ZStack {
					Circle()
						.trim(from: 0, to: downloadProgress)
						.stroke(Color.accentColor, style: StrokeStyle(lineWidth: 2.3, lineCap: .round))
						.rotationEffect(.degrees(-90))
						.frame(width: 31, height: 31)
						.animation(.smooth, value: downloadProgress)

					Image(systemName: downloadProgress >= 0.75 ? "archivebox" : "square.fill")
						.foregroundStyle(.tint)
						.font(.footnote).bold()
				}
				.onTapGesture {
					if downloadProgress <= 0.75 {
						downloadManager.cancelDownload(currentDownload)
					}
				}
				.compatTransition()
			} else {
				Button {
					_handleDownload()
				} label: {
					if isDownloadingPaidApp {
						ProgressView()
							.scaleEffect(0.8)
							.padding(.horizontal, 24)
							.padding(.vertical, 6)
					} else {
						Text(_getButtonText())
							.lineLimit(0)
							.font(.headline.bold())
							.foregroundStyle(_getButtonColor())
							.padding(.horizontal, 24)
							.padding(.vertical, 6)
							.background(Color(uiColor: .quaternarySystemFill))
							.clipShape(Capsule())
					}
				}
				.buttonStyle(.borderless)
				.disabled(isDownloadingPaidApp)
				.compatTransition()
			}
		}
		.onAppear(perform: setupObserver)
		.onDisappear { cancellable?.cancel() }
		.onChange(of: downloadManager.downloads.description) { _ in
			setupObserver()
		}
		.animation(.easeInOut(duration: 0.3), value: downloadManager.getDownload(by: app.currentUniqueId) != nil)
	}

	private func setupObserver() {
		cancellable?.cancel()
		guard let download = downloadManager.getDownload(by: app.currentUniqueId) else {
			downloadProgress = 0
			return
		}
		downloadProgress = download.overallProgress

		let publisher = Publishers.CombineLatest(
			download.$progress,
			download.$unpackageProgress
		)

		cancellable = publisher.sink { _, _ in
			downloadProgress = download.overallProgress
		}
	}
	
	// MARK: - Download Handling
	private func _handleDownload() {
		print("🔍 DownloadButtonView: _handleDownload 被调用")
		print("🔍 DownloadButtonView: app.lock = \(app.lock ?? "nil")")
		print("🔍 DownloadButtonView: app.currentDownloadUrl = \(app.currentDownloadUrl?.absoluteString ?? "nil")")
		
		// 检查是否是收费应用
		if app.lock == "1" && app.currentDownloadUrl == nil {
			// 收费应用，显示解锁弹窗
			print("🔍 DownloadButtonView: 显示解锁弹窗")
			onShowUnlockSheet?()
		} else if let url = app.currentDownloadUrl {
			// 免费应用或已有下载链接，直接下载
			print("🔍 DownloadButtonView: 直接下载")
			_ = downloadManager.startDownload(from: url, id: app.currentUniqueId)
		}
	}
	
	private func _downloadPaidApp() {
		guard let source = source else {
			print("🔍 DownloadButtonView: 无法获取源信息")
			return
		}
		
		isDownloadingPaidApp = true
		
		Task {
			let response = await UnlockManager.shared.downloadPaidApp(app: app, source: source)
			
			await MainActor.run {
				isDownloadingPaidApp = false
				
				if response.isUnlocked {
					print("🔍 DownloadButtonView: 收费应用下载已启动")
				} else {
					print("🔍 DownloadButtonView: 收费应用下载失败: \(response.message)")
					// 可以在这里显示错误提示
				}
			}
		}
	}
	
	private func _getButtonText() -> String {
		if app.lock == "1" && app.currentDownloadUrl == nil {
			return "解锁"
		} else {
			return "获取"
		}
	}
	
	private func _getButtonColor() -> Color {
		if app.lock == "1" && app.currentDownloadUrl == nil {
			return .orange
		} else {
			return .accentColor
		}
	}
	
}
