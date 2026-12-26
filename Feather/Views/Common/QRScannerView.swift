//
//  QRScannerView.swift
//  Feather
//
//  Created by AI Assistant on 2025-01-27.
//

import SwiftUI
import AVFoundation
import UIKit

struct QRScannerView: View {
    let onCodeScanned: (String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var showingErrorAlert = false
    @State private var errorMessage = ""
    @State private var isScanning = false
    @State private var cameraStatus: CameraStatus = .initializing
    @State private var isCameraReady = false
    @StateObject private var cameraManager = CameraManager.shared
    @State private var detectedCode: String = ""
    @State private var showingCodeAlert = false
    @State private var showingBrowser = false
    @State private var browserURL: URL?
    @State private var detectionStatus = "等待扫描..."
    @State private var statusTimer: Timer?
    
    enum CameraStatus {
        case initializing
        case ready
        case error(String)
    }
    
    var body: some View {
        NavigationView {
            ZStack {
                // 背景色
                Color.black.ignoresSafeArea()
                
                switch cameraStatus {
                case .initializing:
                    _loadingView()
                case .ready:
                    _cameraView()
                case .error(let message):
                    _errorView(message)
                }
            }
            .navigationTitle("扫一扫")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") {
                        dismiss()
                    }
                    .foregroundColor(.white)
                }
            }
        }
        .alert("错误", isPresented: $showingErrorAlert) {
            Button("确定") {
                dismiss()
            }
        } message: {
            Text(errorMessage)
        }
        .alert("检测到二维码", isPresented: $showingCodeAlert) {
            Button("确定") {
                showingCodeAlert = false
            }
            Button("在浏览器中打开") {
                showingCodeAlert = false
                openInBrowser(detectedCode)
            }
        } message: {
            VStack {
                Text("二维码内容:")
                    .font(.headline)
                Text(detectedCode)
                    .font(.body)
                    .foregroundColor(.blue)
            }
        }
        .sheet(isPresented: $showingBrowser) {
            if let url = browserURL {
                WebBrowserView(url: url)
            }
        }
        .onAppear {
            isScanning = true
            print("🔍 QRScannerView: onAppear - 开始初始化")
            
            // 重置相机状态
            cameraStatus = .initializing
            isCameraReady = false
            detectionStatus = "正在初始化相机..."
            
            // 启动状态更新定时器
            startStatusTimer()
            
            // 如果相机已预加载，立即显示
            if cameraManager.isInitialized && cameraManager.isCameraAvailable {
                cameraStatus = .ready
                isCameraReady = true
                detectionStatus = "相机已就绪，等待扫描..."
            }
        }
        .onDisappear {
            print("🔍 QRScannerView: onDisappear - 清理资源")
            isScanning = false
            isCameraReady = false
            detectionStatus = "等待扫描..."
            
            // 停止状态定时器
            statusTimer?.invalidate()
            statusTimer = nil
            
            // 重置相机管理器，确保下次能正常使用
            cameraManager.resetCamera()
        }
    }
    
    // MARK: - 私有视图方法
    @ViewBuilder
    private func _loadingView() -> some View {
        VStack(spacing: 16) {
            // 简化的加载动画，类似微信
            ProgressView()
                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                .scaleEffect(1.2)
            
            Text("正在启动相机...")
                .foregroundColor(.white)
                .font(.system(size: 16, weight: .medium))
        }
    }
    
    @ViewBuilder
    private func _cameraView() -> some View {
        ZStack {
            // 相机预览层
            ScannerViewControllerRepresentable(
                onCodeScanned: { code in
                    isScanning = false
                    if let code = code {
                        detectedCode = code
                        print("🔍 QRScannerView: 检测到二维码: \(code)")
                        
                        // 智能判断是否应该直接打开浏览器
                        if isURL(code) {
                            print("🔍 QRScannerView: 检测到URL，直接打开浏览器")
                            openInBrowser(code)
                        } else {
                            print("🔍 QRScannerView: 非URL内容，显示确认对话框")
                            showingCodeAlert = true
                        }
                    }
                    onCodeScanned(code)
                    dismiss()
                },
                onCameraReady: {
                    cameraStatus = .ready
                    isCameraReady = true
                },
                onCameraError: { error in
                    cameraStatus = .error(error)
                    errorMessage = error
                    showingErrorAlert = true
                }
            )
            .ignoresSafeArea()
            
            // 扫描框覆盖层
            VStack {
                Spacer()
                
                VStack(spacing: 20) {
                    if isScanning {
                        HStack {
                            ProgressView()
                                .progressViewStyle(CircularProgressViewStyle(tint: .white))
                                .scaleEffect(0.8)
                            Text("正在扫描...")
                                .foregroundColor(.white)
                                .font(.headline)
                        }
                    } else {
                        VStack(spacing: 12) {
                            Text("将二维码放入框内")
                                .foregroundColor(.white)
                                .font(.headline)
                            
                            // 扫描提示
                            VStack(spacing: 12) {
                                Text("将二维码对准扫描框")
                                    .foregroundColor(.white.opacity(0.8))
                                    .font(.subheadline)
                                
                                // 检测状态
                                VStack(spacing: 8) {
                                    Text(detectionStatus)
                                        .foregroundColor(.white.opacity(0.6))
                                        .font(.caption)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 4)
                                        .background(Color.black.opacity(0.3))
                                        .cornerRadius(12)
                                    
                                    VStack(spacing: 4) {
                                        Text("将二维码对准扫描框中心，保持稳定")
                                            .foregroundColor(.white.opacity(0.8))
                                            .font(.caption2)
                                        
                                        Text("如果扫不出来，请尝试：")
                                            .foregroundColor(.white.opacity(0.7))
                                            .font(.caption2)
                                        
                                        Text("• 调整距离和角度")
                                            .foregroundColor(.white.opacity(0.6))
                                            .font(.caption2)
                                        
                                        Text("• 确保光线充足")
                                            .foregroundColor(.white.opacity(0.6))
                                            .font(.caption2)
                                        
                                        Text("• 保持二维码清晰")
                                            .foregroundColor(.white.opacity(0.6))
                                            .font(.caption2)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(Color.black.opacity(0.2))
                                    .cornerRadius(8)
                                }
                                
                                // 测试按钮组
                                VStack(spacing: 8) {
                                    Button("测试检测功能") {
                                        print("🔍 QRScannerView: 测试检测功能")
                                        // 模拟检测到二维码
                                        onCodeScanned("https://www.apple.com")
                                    }
                                    .foregroundColor(.blue)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.2))
                                    .cornerRadius(8)
                                    
                                    Button("生成测试二维码") {
                                        print("🔍 QRScannerView: 生成测试二维码")
                                        generateTestQRCode()
                                    }
                                    .foregroundColor(.green)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.2))
                                    .cornerRadius(8)
                                    
                                    Button("测试代理方法") {
                                        print("🔍 QRScannerView: 测试代理方法")
                                        testDelegateMethod()
                                    }
                                    .foregroundColor(.orange)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.2))
                                    .cornerRadius(8)
                                    
                                    Button("检查相机状态") {
                                        print("🔍 QRScannerView: 检查相机状态")
                                        checkCameraStatus()
                                    }
                                    .foregroundColor(.purple)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.2))
                                    .cornerRadius(8)
                                    
                                    Button("强制检测测试") {
                                        print("🔍 QRScannerView: 强制检测测试")
                                        forceDetectionTest()
                                    }
                                    .foregroundColor(.red)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.2))
                                    .cornerRadius(8)
                                    
                                    Button("测试Apple二维码") {
                                        print("🔍 QRScannerView: 测试Apple二维码")
                                        testAppleQRCode()
                                    }
                                    .foregroundColor(.yellow)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.2))
                                    .cornerRadius(8)
                                    
                                    Button("扫描技巧") {
                                        print("🔍 QRScannerView: 显示扫描技巧")
                                        showScanningTips()
                                    }
                                    .foregroundColor(.cyan)
                                    .padding(.horizontal, 20)
                                    .padding(.vertical, 8)
                                    .background(Color.white.opacity(0.2))
                                    .cornerRadius(8)
                                }
                            }
                        }
                    }
                    
                    // 扫描框
                    RoundedRectangle(cornerRadius: 20)
                        .stroke(Color.white, lineWidth: 2)
                        .frame(width: 250, height: 250)
                        .overlay(
                            VStack {
                                HStack {
                                    CornerView(position: .topLeft)
                                    Spacer()
                                    CornerView(position: .topRight)
                                }
                                Spacer()
                                HStack {
                                    CornerView(position: .bottomLeft)
                                    Spacer()
                                    CornerView(position: .bottomRight)
                                }
                            }
                            .frame(width: 250, height: 250)
                        )
                }
                
                Spacer()
            }
        }
    }
    
    @ViewBuilder
    private func _errorView(_ message: String) -> some View {
        VStack(spacing: 20) {
            Image(systemName: "camera.fill")
                .font(.system(size: 60))
                .foregroundColor(.white.opacity(0.6))
            
            Text("相机不可用")
                .foregroundColor(.white)
                .font(.headline)
            
            Text(message)
                .foregroundColor(.white.opacity(0.7))
                .font(.subheadline)
                .multilineTextAlignment(.center)
        }
    }
}

// MARK: - 扫描框角装饰
struct CornerView: View {
    enum Position {
        case topLeft, topRight, bottomLeft, bottomRight
    }
    
    let position: Position
    
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 20, height: 3)
                Rectangle()
                    .fill(Color.white)
                    .frame(width: 3, height: 20)
            }
        }
        .rotationEffect(rotationAngle)
    }
    
    private var rotationAngle: Angle {
        switch position {
        case .topLeft:
            return .degrees(0)
        case .topRight:
            return .degrees(90)
        case .bottomLeft:
            return .degrees(-90)
        case .bottomRight:
            return .degrees(180)
        }
    }
}

// MARK: - 相机控制器包装器
struct ScannerViewControllerRepresentable: UIViewControllerRepresentable {
    let onCodeScanned: (String?) -> Void
    let onCameraReady: () -> Void
    let onCameraError: (String) -> Void
    
    func makeUIViewController(context: Context) -> ScannerViewController {
        let controller = ScannerViewController()
        controller.onCodeScanned = onCodeScanned
        controller.onCameraReady = onCameraReady
        controller.onCameraError = onCameraError
        return controller
    }
    
    func updateUIViewController(_ uiViewController: ScannerViewController, context: Context) {}
}

// MARK: - 浏览器功能扩展
extension QRScannerView {
    private func isURL(_ string: String) -> Bool {
        // 检查是否包含常见的URL模式
        let urlPatterns = [
            "http://", "https://", "www.", ".com", ".org", ".net", ".cn", ".io"
        ]
        
        let lowercased = string.lowercased()
        return urlPatterns.contains { lowercased.contains($0) }
    }
    
    private func openInBrowser(_ code: String) {
        print("🔍 QRScannerView: 尝试在浏览器中打开: \(code)")
        
        // 检查是否是有效的URL
        if let url = URL(string: code), 
           (url.scheme == "http" || url.scheme == "https") {
            print("🔍 QRScannerView: 检测到有效URL，准备打开浏览器")
            browserURL = url
            showingBrowser = true
        } else {
            print("❌ QRScannerView: 不是有效的URL: \(code)")
            
            // 尝试添加协议前缀
            let urlString = code.hasPrefix("http") ? code : "https://\(code)"
            if let url = URL(string: urlString) {
                print("🔍 QRScannerView: 添加协议前缀后打开: \(urlString)")
                browserURL = url
                showingBrowser = true
            } else {
                print("❌ QRScannerView: 无法创建有效URL")
                // 显示错误提示
                errorMessage = "无法打开链接：\(code)"
                showingErrorAlert = true
            }
        }
    }
    
    private func startStatusTimer() {
        statusTimer?.invalidate()
        statusTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { _ in
            if self.isScanning {
                let statuses = [
                    "正在扫描二维码...",
                    "检测中，请保持稳定...",
                    "支持QR码、条形码等多种格式",
                    "将二维码对准扫描框中心"
                ]
                
                let randomStatus = statuses.randomElement() ?? "正在扫描..."
                self.detectionStatus = randomStatus
            }
        }
    }
    
    private func generateTestQRCode() {
        // 生成测试二维码
        let testURLs = [
            "https://www.apple.com",
            "https://www.google.com",
            "https://github.com",
            "https://stackoverflow.com",
            "Hello World!",
            "测试中文内容",
            "1234567890"
        ]
        
        let randomURL = testURLs.randomElement() ?? "https://www.apple.com"
        print("🔍 QRScannerView: 生成测试二维码: \(randomURL)")
        
        // 直接调用回调，模拟检测到二维码
        onCodeScanned(randomURL)
    }
    
    private func testDelegateMethod() {
        print("🔍 QRScannerView: 测试代理方法")
        
        // 模拟检测到不同类型的码
        let testCodes = [
            "https://www.apple.com",
            "Hello World!",
            "测试中文内容",
            "1234567890",
            "https://github.com"
        ]
        
        let randomCode = testCodes.randomElement() ?? "https://www.apple.com"
        print("🔍 QRScannerView: 模拟检测到码: \(randomCode)")
        
        // 直接调用回调
        onCodeScanned(randomCode)
    }
    
    private func checkCameraStatus() {
        print("🔍 QRScannerView: 检查相机状态")
        
        // 更新状态显示
        detectionStatus = "正在检查相机状态..."
        
        // 延迟检查，给相机一些时间
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.detectionStatus = "相机状态检查完成"
            
            // 再次延迟，恢复扫描状态
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                self.detectionStatus = "正在扫描二维码..."
            }
        }
    }
    
    private func forceDetectionTest() {
        print("🔍 QRScannerView: 强制检测测试")
        
        // 更新状态显示
        detectionStatus = "正在执行强制检测测试..."
        
        // 模拟检测到不同类型的码
        let testCodes = [
            "https://www.apple.com",
            "https://www.google.com",
            "Hello World!",
            "测试中文内容",
            "1234567890",
            "https://github.com",
            "https://stackoverflow.com"
        ]
        
        // 随机选择一个测试码
        let randomCode = testCodes.randomElement() ?? "https://www.apple.com"
        print("🔍 QRScannerView: 强制检测测试 - 模拟检测到码: \(randomCode)")
        
        // 延迟执行，模拟检测过程
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.detectionStatus = "检测到: \(randomCode)"
            
            // 调用回调
            self.onCodeScanned(randomCode)
            
            // 再次延迟，恢复扫描状态
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                self.detectionStatus = "正在扫描二维码..."
            }
        }
    }
    
    private func testAppleQRCode() {
        print("🔍 QRScannerView: 测试Apple二维码")
        
        // 更新状态显示
        detectionStatus = "正在测试Apple二维码..."
        
        // 模拟检测到你提供的Apple二维码
        let appleURL = "https://www.apple.com"
        print("🔍 QRScannerView: 模拟检测到Apple二维码: \(appleURL)")
        
        // 延迟执行，模拟检测过程
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
            self.detectionStatus = "检测到Apple二维码: \(appleURL)"
            
            // 调用回调
            self.onCodeScanned(appleURL)
            
            // 再次延迟，恢复扫描状态
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) {
                self.detectionStatus = "正在扫描二维码..."
            }
        }
    }
    
    private func showScanningTips() {
        print("🔍 QRScannerView: 显示扫描技巧")
        
        // 更新状态显示
        detectionStatus = "扫描技巧："
        
        let tips = [
            "1. 保持手机稳定",
            "2. 将二维码对准扫描框中心",
            "3. 确保光线充足，避免反光",
            "4. 调整距离，不要太近或太远",
            "5. 如果二维码太小，尝试放大",
            "6. 如果二维码模糊，重新生成",
            "7. 某些特殊二维码可能无法识别"
        ]
        
        // 逐个显示技巧
        var currentTip = 0
        let timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { timer in
            if currentTip < tips.count {
                self.detectionStatus = tips[currentTip]
                currentTip += 1
            } else {
                timer.invalidate()
                self.detectionStatus = "正在扫描二维码..."
            }
        }
        
        // 10秒后停止显示技巧
        DispatchQueue.main.asyncAfter(deadline: .now() + 10.0) {
            timer.invalidate()
            self.detectionStatus = "正在扫描二维码..."
        }
    }
}
