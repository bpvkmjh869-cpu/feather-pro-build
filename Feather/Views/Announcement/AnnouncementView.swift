//
//  AnnouncementView.swift
//  Feather
//
//  Created by Assistant on 2025-01-09.
//

import SwiftUI
import WebKit

struct AnnouncementView: View {
    let announcement: Announcement
    let onDismiss: () -> Void
    
    @State private var isPresented = true
    
    var body: some View {
        if isPresented {
            ZStack {
                // 背景遮罩
                Color.black.opacity(0.4)
                    .ignoresSafeArea()
                    .onTapGesture {
                        dismissAnnouncement()
                    }
                
                // 公告卡片容器 - 居中显示
                VStack {
                    Spacer()
                    
                    HStack {
                        Spacer()
                        
                        // 公告卡片
                        VStack(spacing: 12) {
                            // 标题栏
                            HStack {
                                // 图标
                                Image(systemName: announcement.type.iconName)
                                    .foregroundColor(Color(announcement.type.color))
                                    .font(.title2)
                                
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(announcement.title)
                                        .font(.headline)
                                        .foregroundColor(.primary)
                                    
                                    Text(announcement.type.displayName)
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                
                                Spacer()
                                
                                // 关闭按钮
                                Button(action: dismissAnnouncement) {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundColor(.secondary)
                                        .font(.title3)
                                }
                            }
                            
                            // 内容
                            VStack(alignment: .leading, spacing: 12) {
                                // 图片
                                if let imageUrl = announcement.imageUrl, !imageUrl.isEmpty {
                                    AsyncImage(url: URL(string: imageUrl)) { image in
                                        image
                                            .resizable()
                                            .aspectRatio(contentMode: .fit)
                                            .frame(maxHeight: 200)
                                            .cornerRadius(8)
                                    } placeholder: {
                                        Rectangle()
                                            .fill(Color.gray.opacity(0.3))
                                            .frame(height: 200)
                                            .cornerRadius(8)
                                            .overlay(
                                                ProgressView()
                                                    .progressViewStyle(CircularProgressViewStyle())
                                            )
                                    }
                                }
                                
                                // 文本内容
                                if announcement.contentType == .text || announcement.contentType == .mixed {
                                    Text(announcement.content)
                                        .font(.body)
                                        .foregroundColor(.primary)
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                
                                // HTML内容
                                if announcement.contentType == .html || announcement.contentType == .mixed,
                                   let htmlContent = announcement.htmlContent, !htmlContent.isEmpty {
                                    HTMLView(html: htmlContent)
                                        .frame(maxWidth: .infinity)
                                        .background(Color.gray.opacity(0.1))
                                        .cornerRadius(8)
                                }
                            }
                            
                            // 操作按钮
                            HStack(spacing: 12) {
                                Button("关闭") {
                                    dismissAnnouncement()
                                }
                                .buttonStyle(.bordered)
                                
                                Spacer()
                                
                                Button("确定") {
                                    dismissAnnouncement()
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(Color(announcement.type.color))
                            }
                        }
                        .padding(16)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .frame(maxWidth: 320)
                        
                        Spacer()
                    }
                    .padding(.horizontal, 24)
                    
                    Spacer()
                }
            }
            .transition(.opacity.combined(with: .scale))
            .animation(.easeInOut(duration: 0.3), value: isPresented)
        }
    }
    
    private func dismissAnnouncement() {
        withAnimation {
            isPresented = false
        }
        
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            onDismiss()
        }
    }
}

// MARK: - 公告弹窗视图
struct AnnouncementOverlay: View {
    @StateObject private var announcementManager = AnnouncementManager.shared
    
    var body: some View {
        Group {
            if announcementManager.shouldShowAnnouncement,
               let announcement = announcementManager.currentAnnouncement {
                AnnouncementView(announcement: announcement) {
                    announcementManager.dismissAnnouncement()
                }
            }
        }
    }
}

// MARK: - 预览
struct AnnouncementView_Previews: PreviewProvider {
    static var previews: some View {
        AnnouncementView(
            announcement: Announcement(
                id: "1",
                title: "重要通知",
                content: "这是一条重要的系统公告，请用户仔细阅读相关内容。",
                contentType: .text,
                htmlContent: nil,
                imageUrl: nil,
                type: .warning,
                priority: 1,
                displayMode: .once,
                displayInterval: nil,
                startDate: nil,
                endDate: nil,
                isActive: true,
                isEditable: true,
                createdAt: "",
                updatedAt: ""
            )
        ) {
            print("Dismissed")
        }
    }
}

// MARK: - HTML渲染视图
struct HTMLView: View {
    let html: String
    @State private var webViewHeight: CGFloat = 0
    
    var body: some View {
        WKWebViewRepresentable(html: html, webViewHeight: $webViewHeight)
            .frame(height: webViewHeight > 0 ? webViewHeight : 0)
    }
}

// MARK: - WKWebView包装器
struct WKWebViewRepresentable: UIViewRepresentable {
    let html: String
    @Binding var webViewHeight: CGFloat
    
    func makeUIView(context: Context) -> WKWebView {
        let webView = WKWebView()
        webView.isOpaque = false
        webView.backgroundColor = UIColor.clear
        webView.scrollView.isScrollEnabled = false
        webView.scrollView.bounces = false
        webView.scrollView.showsVerticalScrollIndicator = false
        webView.scrollView.showsHorizontalScrollIndicator = false
        
        // 禁用用户交互
        webView.isUserInteractionEnabled = false
        
        // 设置导航代理
        webView.navigationDelegate = context.coordinator
        
        return webView
    }
    
    func updateUIView(_ webView: WKWebView, context: Context) {
        // 创建完整的HTML文档
        let fullHTML = """
        <!DOCTYPE html>
        <html>
        <head>
            <meta charset="UTF-8">
            <meta name="viewport" content="width=device-width, initial-scale=1.0">
            <style>
                body {
                    font-family: -apple-system, BlinkMacSystemFont, 'Segoe UI', Roboto, sans-serif;
                    margin: 0;
                    padding: 8px;
                    line-height: 1.6;
                    color: #333;
                    background: transparent;
                }
                * {
                    box-sizing: border-box;
                }
                h1, h2, h3, h4, h5, h6 {
                    margin: 8px 0;
                }
                p {
                    margin: 4px 0;
                }
                ul, ol {
                    margin: 8px 0;
                    padding-left: 20px;
                }
            </style>
        </head>
        <body>
            \(html)
        </body>
        </html>
        """
        
        print("🔔 [HTMLView] 加载HTML内容: \(html.prefix(100))...")
        webView.loadHTMLString(fullHTML, baseURL: nil)
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, WKNavigationDelegate {
        var parent: WKWebViewRepresentable
        
        init(_ parent: WKWebViewRepresentable) {
            self.parent = parent
        }
        
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            print("🔔 [HTMLView] HTML加载完成")
            
            // 获取内容高度
            webView.evaluateJavaScript("document.body.scrollHeight") { (result, error) in
                if let height = result as? CGFloat {
                    print("🔔 [HTMLView] 内容高度: \(height)")
                    DispatchQueue.main.async {
                        self.parent.webViewHeight = height
                    }
                }
            }
        }
    }
}
