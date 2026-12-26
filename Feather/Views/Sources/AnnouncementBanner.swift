//
//  AnnouncementBanner.swift
//  Feather
//
//  Created by AI Assistant on 2025-01-27.
//

import SwiftUI
import AltSourceKit

struct AnnouncementBanner: View {
    let message: String
    
    var body: some View {
        if !message.isEmpty {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    // 公告图标
                    Image(systemName: "megaphone.fill")
                        .foregroundColor(.accentColor)
                        .font(.system(size: 16, weight: .medium))
                    
                    // 公告内容
                    VStack(alignment: .leading, spacing: 4) {
                        Text("软件源公告")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(.primary)
                        
                        Text(message)
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .lineLimit(nil)
                            .multilineTextAlignment(.leading)
                    }
                    
                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(Color(.systemGray6))
                .cornerRadius(12)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
    }
}

// MARK: - 预览
#Preview {
    VStack(spacing: 20) {
        AnnouncementBanner(message: "欢迎使用我们的软件源！我们提供最新的应用和游戏。")
        
        AnnouncementBanner(message: "这是一个很长的公告消息，用来测试展开和收起功能。当消息内容超过一定长度时，会显示展开/收起按钮，用户可以点击来查看完整内容。")
        
        Spacer()
    }
    .background(Color(.systemGroupedBackground))
}
