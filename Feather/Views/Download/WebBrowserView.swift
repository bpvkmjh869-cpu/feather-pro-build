//
//  WebBrowserView.swift
//  Feather
//
//  Created by AI Assistant on 2025-01-27.
//

import SwiftUI
import WebKit

struct WebBrowserView: View {
    let url: URL
    @Environment(\.dismiss) private var dismiss
    @State private var isLoading = true
    @State private var canGoBack = false
    @State private var canGoForward = false
    @State private var currentURL: String = ""
    @State private var showDownloadAlert = false
    @State private var downloadMessage = ""
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // 地址栏
                _addressBar()
                
                // 网页内容
                WebView(
                    url: url,
                    isLoading: $isLoading,
                    canGoBack: $canGoBack,
                    canGoForward: $canGoForward,
                    currentURL: $currentURL,
                    onDownloadStarted: { downloadURL in
                        downloadMessage = "已开始下载：\(downloadURL)"
                        showDownloadAlert = true
                    }
                )
            }
            .navigationTitle("浏览器")
            .navigationBarTitleDisplayMode(.inline)
            .onAppear {
                print("🔍 WebBrowserView: 视图出现，URL: \(url)")
                print("🔍 WebBrowserView: 开始创建WebView")
            }
            .alert("下载提示", isPresented: $showDownloadAlert) {
                Button("确定") {
                    showDownloadAlert = false
                }
            } message: {
                Text(downloadMessage)
            }
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") {
                        dismiss()
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 12) {
                        // 后退按钮
                        Button(action: {
                            WebView.currentWebView?.goBack()
                        }) {
                            Image(systemName: "chevron.left")
                        }
                        .disabled(!canGoBack)
                        
                        // 前进按钮
                        Button(action: {
                            WebView.currentWebView?.goForward()
                        }) {
                            Image(systemName: "chevron.right")
                        }
                        .disabled(!canGoForward)
                        
                        // 刷新/停止按钮
                        Button(action: {
                            if isLoading {
                                WebView.currentWebView?.stopLoading()
                            } else {
                                WebView.currentWebView?.reload()
                            }
                        }) {
                            Image(systemName: isLoading ? "xmark" : "arrow.clockwise")
                        }
                    }
                }
            }
        }
    }
    
    @ViewBuilder
    private func _addressBar() -> some View {
        HStack {
            Image(systemName: "globe")
                .foregroundColor(.secondary)
            
            Text(currentURL.isEmpty ? url.absoluteString : currentURL)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            
            Spacer()
            
            if isLoading {
                ProgressView()
                    .scaleEffect(0.8)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color(UIColor.systemGray6))
    }
}

// MARK: - WebView
struct WebView: UIViewRepresentable {
    let url: URL
    @Binding var isLoading: Bool
    @Binding var canGoBack: Bool
    @Binding var canGoForward: Bool
    @Binding var currentURL: String
    let onDownloadStarted: (String) -> Void
    
    // 静态WebView引用，用于操作
    static var currentWebView: WKWebView?
    
    func makeUIView(context: Context) -> WKWebView {
        print("🔍 WebView: 创建WKWebView，URL: \(url)")
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        
        // 添加网络权限配置
        configuration.preferences.javaScriptEnabled = true
        configuration.preferences.javaScriptCanOpenWindowsAutomatically = true
        
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.allowsBackForwardNavigationGestures = true
        
        // 设置静态WebView引用
        WebView.currentWebView = webView
        
        print("🔍 WebView: WKWebView创建完成")
        return webView
    }
    
    func updateUIView(_ webView: WKWebView, context: Context) {
        // 只在第一次创建WebView时加载初始URL
        if !context.coordinator.hasLoadedInitialURL {
            print("🔍 WebView: 开始加载URL: \(url)")
            let request = URLRequest(url: url)
            webView.load(request)
            context.coordinator.hasLoadedInitialURL = true
            print("🔍 WebView: URL加载请求已发送")
        }
    }
    
    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }
    
    class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let parent: WebView
        var hasLoadedInitialURL = false
        
        init(_ parent: WebView) {
            self.parent = parent
        }
        
        
        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            print("🔍 WebView: 开始加载页面")
            parent.isLoading = true
        }
        
        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            print("🔍 WebView: 页面加载完成")
            parent.isLoading = false
            parent.canGoBack = webView.canGoBack
            parent.canGoForward = webView.canGoForward
            parent.currentURL = webView.url?.absoluteString ?? ""
            print("🔍 WebView: 当前URL: \(parent.currentURL)")
        }
        
        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            print("❌ WebView: 页面加载失败: \(error.localizedDescription)")
            if let nsError = error as NSError? {
                print("❌ WebView: 错误代码: \(nsError.code)")
                print("❌ WebView: 错误域: \(nsError.domain)")
                print("❌ WebView: 错误信息: \(nsError.localizedDescription)")
            }
            parent.isLoading = false
        }
        
        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            print("❌ WebView: 页面加载失败(Provisional): \(error.localizedDescription)")
            if let nsError = error as NSError? {
                print("❌ WebView: 错误代码: \(nsError.code)")
                print("❌ WebView: 错误域: \(nsError.domain)")
                print("❌ WebView: 错误信息: \(nsError.localizedDescription)")
            }
            parent.isLoading = false
        }
        
        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            
            print("🔍 WebView: 导航到URL: \(url.absoluteString)")
            
            // 检查是否是直接下载链接
            if self._isDirectDownloadURL(url) {
                print("🔍 WebView: 检测到下载链接，开始下载: \(url.absoluteString)")
                // 取消导航，直接开始下载
                decisionHandler(.cancel)
                
                // 启动下载
                DispatchQueue.main.async {
                    _ = DownloadManager.shared.startDownload(from: url, id: "WebBrowserDownload_\(UUID().uuidString)")
                    // 触发下载提示
                    self.parent.onDownloadStarted(url.absoluteString)
                }
            } else {
                // 普通网页链接，允许导航
                decisionHandler(.allow)
            }
        }
        
        // 处理下载响应
        func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
            guard let response = navigationResponse.response as? HTTPURLResponse,
                  let url = navigationResponse.response.url else {
                decisionHandler(.allow)
                return
            }
            
            print("🔍 WebView: 响应URL: \(url.absoluteString)")
            print("🔍 WebView: Content-Type: \(response.allHeaderFields["Content-Type"] ?? "unknown")")
            
            // 检查Content-Type是否为下载类型
            if let contentType = response.allHeaderFields["Content-Type"] as? String {
                let downloadContentTypes = [
                    "application/octet-stream",
                    "application/zip",
                    "application/x-zip-compressed",
                    "application/x-ipa",
                    "application/vnd.android.package-archive",
                    "application/x-debian-package",
                    "application/x-dmg",
                    "application/x-pkg"
                ]
                
                if downloadContentTypes.contains(where: { contentType.lowercased().contains($0.lowercased()) }) {
                    print("🔍 WebView: 检测到下载响应，开始下载: \(url.absoluteString)")
                    decisionHandler(.cancel)
                    
                    // 启动下载
                    DispatchQueue.main.async {
                        _ = DownloadManager.shared.startDownload(from: url, id: "WebBrowserDownload_\(UUID().uuidString)")
                        // 触发下载提示
                        self.parent.onDownloadStarted(url.absoluteString)
                    }
                    return
                }
            }
            
            // 检查文件扩展名
            if self._isDirectDownloadURL(url) {
                print("🔍 WebView: 检测到下载文件，开始下载: \(url.absoluteString)")
                decisionHandler(.cancel)
                
                // 启动下载
                DispatchQueue.main.async {
                    _ = DownloadManager.shared.startDownload(from: url, id: "WebBrowserDownload_\(UUID().uuidString)")
                    // 触发下载提示
                    self.parent.onDownloadStarted(url.absoluteString)
                }
                return
            }
            
            // 允许其他响应
            decisionHandler(.allow)
        }
        
        // MARK: - URL Detection Helper
        private func _isDirectDownloadURL(_ url: URL) -> Bool {
            let pathExtension = url.pathExtension.lowercased()
            let directDownloadExtensions = ["ipa", "zip", "dmg", "pkg", "deb", "apk", "exe", "msi"]
            
            // 排除常见的页面文件类型
            let pageExtensions = ["php", "html", "htm", "asp", "aspx", "jsp", "py", "rb", "go", "js", "css", "xml", "json"]
            if pageExtensions.contains(pathExtension) {
                return false
            }
            
            // 检查URL是否包含下载相关的关键词
            let urlString = url.absoluteString.lowercased()
            let downloadKeywords = ["download", "file", "attachment", "direct"]
            let hasDownloadKeyword = downloadKeywords.contains { urlString.contains($0) }
            
            return directDownloadExtensions.contains(pathExtension) || hasDownloadKeyword
        }
    }
}

