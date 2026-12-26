//
//  ScannerViewController.swift
//  Feather
//
//  Created by AI Assistant on 2025-01-27.
//

import UIKit
import AVFoundation

class ScannerViewController: UIViewController {
    var onCodeScanned: ((String?) -> Void)?
    var onCameraReady: (() -> Void)?
    var onCameraError: ((String) -> Void)?
    
    private var captureSession: AVCaptureSession?
    private var previewLayer: AVCaptureVideoPreviewLayer?
    private var isSessionRunning = false
    private var debugTimer: Timer?
    private var detectedCodes: [String] = []
    private var hasAttemptedRecreation = false
    private var isConfiguring = false
    
    override func viewDidLoad() {
        super.viewDidLoad()
        setupCamera()
    }
    
    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        print("🔍 ScannerViewController: viewWillAppear - 准备启动相机")
        
        // 重置重试标志
        hasAttemptedRecreation = false
        
        // 重新配置相机，避免黑屏问题
        if captureSession == nil {
            configureCaptureSession()
        } else {
            startSession()
        }
        
        // 添加调试信息
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            if let session = self?.captureSession {
                print("🔍 ScannerViewController: 相机状态检查 - 会话运行: \(session.isRunning)")
                print("🔍 ScannerViewController: 相机状态检查 - 输入数量: \(session.inputs.count)")
                print("🔍 ScannerViewController: 相机状态检查 - 输出数量: \(session.outputs.count)")
                
                // 检查元数据输出
                if let metadataOutput = session.outputs.first(where: { $0 is AVCaptureMetadataOutput }) as? AVCaptureMetadataOutput {
                    print("🔍 ScannerViewController: 元数据输出代理: \(metadataOutput.metadataObjectsDelegate != nil)")
                    print("🔍 ScannerViewController: 元数据对象类型: \(metadataOutput.metadataObjectTypes)")
                    
                    // 强制测试代理方法
                    print("🔍 ScannerViewController: 强制测试代理方法设置")
                    self?.testDelegateMethodDirectly(metadataOutput: metadataOutput)
                }
            }
        }
        
        // 启动调试定时器
        startDebugTimer()
    }
    
    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        print("🔍 ScannerViewController: viewWillDisappear - 准备停止相机")
        
        // 停止调试定时器
        debugTimer?.invalidate()
        debugTimer = nil
        
        // 停止相机但保持会话，避免黑屏
        if isSessionRunning {
            stopSession()
        }
    }
    
    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        updatePreviewLayerFrame()
        
        // 只在必要时重新设置检测区域，避免重复配置
        if let session = captureSession,
           let metadataOutput = session.outputs.first(where: { $0 is AVCaptureMetadataOutput }) as? AVCaptureMetadataOutput {
            
            // 检查检测区域是否已经是全屏
            let currentRect = metadataOutput.rectOfInterest
            let fullScreenRect = CGRect(x: 0, y: 0, width: 1, height: 1)
            
            if currentRect != fullScreenRect {
                metadataOutput.rectOfInterest = fullScreenRect
                print("🔍 ScannerViewController: viewDidLayoutSubviews - 重新设置检测区域为全屏")
            }
            
            // 检查元数据对象类型是否已设置
            if metadataOutput.metadataObjectTypes != [.qr] {
                metadataOutput.metadataObjectTypes = [.qr]
                print("🔍 ScannerViewController: 重新设置元数据对象类型: \(metadataOutput.metadataObjectTypes)")
            }
        }
    }
    
    // MARK: - 相机设置
    private func setupCamera() {
        // 检查相机权限
        checkCameraPermission { [weak self] granted in
            DispatchQueue.main.async {
                if granted {
                    self?.configureCaptureSession()
                } else {
                    self?.onCameraError?("相机权限被拒绝")
                }
            }
        }
    }
    
    private func checkCameraPermission(completion: @escaping (Bool) -> Void) {
        let authStatus = AVCaptureDevice.authorizationStatus(for: .video)
        print("🔍 ScannerViewController: 相机权限状态: \(authStatus.rawValue)")
        
        switch authStatus {
        case .authorized:
            print("🔍 ScannerViewController: 相机权限已授权")
            completion(true)
        case .notDetermined:
            print("🔍 ScannerViewController: 相机权限未确定，请求权限")
            AVCaptureDevice.requestAccess(for: .video) { granted in
                print("🔍 ScannerViewController: 相机权限请求结果: \(granted)")
                completion(granted)
            }
        case .denied:
            print("❌ ScannerViewController: 相机权限被拒绝")
            completion(false)
        case .restricted:
            print("❌ ScannerViewController: 相机权限受限制")
            completion(false)
        @unknown default:
            print("❌ ScannerViewController: 未知的相机权限状态")
            completion(false)
        }
    }
    
    private func configureCaptureSession() {
        print("🔍 ScannerViewController: 开始配置相机")
        
        // 检查是否已经在配置中，避免重复配置
        if isConfiguring {
            print("🔍 ScannerViewController: 相机配置已在进行中，跳过重复配置")
            return
        }
        
        isConfiguring = true
        
        // 清理之前的会话
        if let oldSession = captureSession {
            oldSession.stopRunning()
            captureSession = nil
        }
        
        // 清理之前的预览层
        if let oldPreviewLayer = previewLayer {
            oldPreviewLayer.removeFromSuperlayer()
            previewLayer = nil
        }
        
        // 优先使用预加载的相机会话
        if let preloadedSession = CameraManager.shared.getPreloadedSession() {
            self.captureSession = preloadedSession
            
            // 为预加载的会话设置元数据输出代理
            if let metadataOutput = preloadedSession.outputs.first(where: { $0 is AVCaptureMetadataOutput }) as? AVCaptureMetadataOutput {
                print("🔍 ScannerViewController: 为预加载会话设置元数据代理，输出数量: \(preloadedSession.outputs.count)")
                
                // 强制重新设置所有配置
                metadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
                metadataOutput.metadataObjectTypes = [.qr, .ean13, .ean8, .code128, .code39, .code93, .pdf417, .aztec, .dataMatrix]
                metadataOutput.rectOfInterest = CGRect(x: 0, y: 0, width: 1, height: 1)
                
                print("🔍 ScannerViewController: 元数据对象类型: \(metadataOutput.metadataObjectTypes)")
                print("🔍 ScannerViewController: 检测区域: \(metadataOutput.rectOfInterest)")
                print("🔍 ScannerViewController: 元数据输出已配置，等待二维码检测")
                
            } else {
                print("🔍 ScannerViewController: 警告 - 预加载会话中没有找到元数据输出")
            }
            
            // 设置预览层
            let previewLayer = AVCaptureVideoPreviewLayer(session: preloadedSession)
            previewLayer.videoGravity = .resizeAspectFill
            previewLayer.frame = view.bounds
            view.layer.addSublayer(previewLayer)
            
            self.previewLayer = previewLayer
            
            // 立即启动相机
            CameraManager.shared.startCamera()
            DispatchQueue.main.async { [weak self] in
                self?.isSessionRunning = true
                self?.isConfiguring = false
                print("🔍 ScannerViewController: 预加载相机启动完成，会话运行状态: \(self?.captureSession?.isRunning ?? false)")
                self?.onCameraReady?()
            }
            return
        }
        
        // 如果没有预加载，则创建新的会话
        let session = AVCaptureSession()
        
        // 使用更稳定的预设
        if session.canSetSessionPreset(.high) {
            session.sessionPreset = .high
        }
        
        // 获取后置摄像头
        guard let videoDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let videoDeviceInput = try? AVCaptureDeviceInput(device: videoDevice),
              session.canAddInput(videoDeviceInput) else {
            onCameraError?("无法访问相机设备")
            isConfiguring = false
            return
        }
        
        // 配置相机对焦和曝光
        do {
            try videoDevice.lockForConfiguration()
            
            // 设置自动对焦
            if videoDevice.isFocusModeSupported(.continuousAutoFocus) {
                videoDevice.focusMode = .continuousAutoFocus
            }
            
            // 设置自动曝光
            if videoDevice.isExposureModeSupported(.continuousAutoExposure) {
                videoDevice.exposureMode = .continuousAutoExposure
            }
            
            // 设置白平衡
            if videoDevice.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                videoDevice.whiteBalanceMode = .continuousAutoWhiteBalance
            }
            
            // 设置对焦距离，提高二维码识别率
            if videoDevice.isFocusModeSupported(.autoFocus) {
                videoDevice.focusMode = .autoFocus
            }
            
            // 设置曝光补偿，提高对比度
            if videoDevice.isExposureModeSupported(.autoExpose) {
                videoDevice.exposureMode = .autoExpose
            }
            
            videoDevice.unlockForConfiguration()
            print("🔍 ScannerViewController: 相机对焦和曝光设置完成")
        } catch {
            print("❌ ScannerViewController: 相机配置失败: \(error)")
        }
        
        session.addInput(videoDeviceInput)
        
        // 设置元数据输出
        let metadataOutput = AVCaptureMetadataOutput()
        guard session.canAddOutput(metadataOutput) else {
            onCameraError?("无法设置相机输出")
            isConfiguring = false
            return
        }
        
        session.addOutput(metadataOutput)
        metadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
        
        // 支持更多类型的二维码，提高检测率
        metadataOutput.metadataObjectTypes = [.qr, .ean13, .ean8, .code128, .code39, .code93, .pdf417, .aztec, .dataMatrix]
        metadataOutput.rectOfInterest = CGRect(x: 0, y: 0, width: 1, height: 1)
        
        // 设置检测参数，提高检测率
        if #available(iOS 10.0, *) {
            metadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.global(qos: .userInitiated))
        } else {
            metadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
        }
        
        print("🔍 ScannerViewController: 设置元数据对象类型: \(metadataOutput.metadataObjectTypes)")
        print("🔍 ScannerViewController: 设置检测区域: \(metadataOutput.rectOfInterest)")
        
        // 延迟设置检测区域，确保预览层已准备好
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            // 重新设置检测区域为全屏
            metadataOutput.rectOfInterest = CGRect(x: 0, y: 0, width: 1, height: 1)
            print("🔍 ScannerViewController: 延迟设置检测区域: \(metadataOutput.rectOfInterest)")
            
            // 强制重新设置元数据对象类型，支持更多格式
            metadataOutput.metadataObjectTypes = [.qr, .ean13, .ean8, .code128, .code39, .code93, .pdf417, .aztec, .dataMatrix, .upce, .code39Mod43, .ean13, .ean8, .code128, .pdf417, .aztec, .dataMatrix, .interleaved2of5, .itf14, .dataMatrix]
            print("🔍 ScannerViewController: 延迟重新设置元数据对象类型: \(metadataOutput.metadataObjectTypes)")
            
            // 强制重新设置代理
            metadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
            print("🔍 ScannerViewController: 延迟重新设置代理")
        }
        
        // 再次延迟设置，确保一切配置完成
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            // 最终检查配置
            print("🔍 ScannerViewController: 最终检查配置")
            print("🔍 ScannerViewController: 最终检测区域: \(metadataOutput.rectOfInterest)")
            print("🔍 ScannerViewController: 最终元数据对象类型: \(metadataOutput.metadataObjectTypes)")
            print("🔍 ScannerViewController: 最终代理设置: \(metadataOutput.metadataObjectsDelegate != nil)")
        }
        
        // 设置预览层
        let previewLayer = AVCaptureVideoPreviewLayer(session: session)
        previewLayer.videoGravity = .resizeAspectFill
        previewLayer.frame = view.bounds
        view.layer.addSublayer(previewLayer)
        
        self.captureSession = session
        self.previewLayer = previewLayer
        
        // 立即启动相机会话
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            session.startRunning()
            DispatchQueue.main.async {
                self?.isSessionRunning = true
                self?.isConfiguring = false
                self?.onCameraReady?()
            }
        }
    }
    
    private func startSession() {
        guard let session = captureSession, !isSessionRunning else { return }
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            session.startRunning()
            DispatchQueue.main.async {
                self?.isSessionRunning = true
            }
        }
    }
    
    private func startSessionWithCompletion(_ completion: @escaping () -> Void) {
        guard let session = captureSession, !isSessionRunning else {
            completion()
            return
        }
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            session.startRunning()
            DispatchQueue.main.async {
                self?.isSessionRunning = true
                completion()
            }
        }
    }
    
    private func stopSession() {
        guard let session = captureSession, isSessionRunning else { return }
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            session.stopRunning()
            DispatchQueue.main.async {
                self?.isSessionRunning = false
            }
        }
    }
    
    private func stopSessionSync() {
        guard let session = captureSession, isSessionRunning else { return }
        
        // 同步停止会话，用于 deinit
        session.stopRunning()
        isSessionRunning = false
    }
    
    private func updatePreviewLayerFrame() {
        previewLayer?.frame = view.bounds
    }
    
    private func startDebugTimer() {
        debugTimer?.invalidate()
        // 减少调试频率，避免过多日志
        debugTimer = Timer.scheduledTimer(withTimeInterval: 20.0, repeats: true) { [weak self] _ in
            self?.debugCameraStatus()
        }
    }
    
    private func testMetadataOutputDelegate() {
        print("🔍 ScannerViewController: 手动测试代理方法")
        
        // 测试代理方法是否被正确设置
        print("🔍 ScannerViewController: 代理方法测试完成")
    }
    
    // 移除直接测试方法，专注于真实二维码检测
    
    // 移除模拟测试方法，专注于真实二维码检测
    
    // MARK: - 手动测试方法
    func testQRCodeDetectionManually() {
        print("🔍 ScannerViewController: 手动测试二维码检测")
        
        // 检查相机状态
        guard let session = captureSession, session.isRunning else {
            print("❌ ScannerViewController: 相机会话未运行，无法测试")
            return
        }
        
        // 检查元数据输出
        guard let metadataOutput = session.outputs.first(where: { $0 is AVCaptureMetadataOutput }) as? AVCaptureMetadataOutput else {
            print("❌ ScannerViewController: 没有找到元数据输出")
            return
        }
        
        print("🔍 ScannerViewController: 相机状态正常，开始手动测试")
        
        // 测试代理方法是否被调用
        let testString = "manual-test-\(Date().timeIntervalSince1970)"
        print("🔍 ScannerViewController: 测试字符串: \(testString)")
        
        // 直接调用代理方法
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            print("🔍 ScannerViewController: 手动触发代理方法测试")
            self.onCodeScanned?(testString)
        }
    }
    
    private func testDelegateMethodDirectly(metadataOutput: AVCaptureMetadataOutput) {
        print("🔍 ScannerViewController: 开始直接测试代理方法")
        
        // 强制重新设置代理和配置
        metadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
        metadataOutput.metadataObjectTypes = [.qr, .ean13, .ean8, .code128, .code39, .code93, .pdf417, .aztec, .dataMatrix]
        metadataOutput.rectOfInterest = CGRect(x: 0, y: 0, width: 1, height: 1)
        
        print("🔍 ScannerViewController: 强制重新设置完成")
        print("🔍 ScannerViewController: 代理已设置: \(String(describing: metadataOutput.metadataObjectsDelegate))")
        print("🔍 ScannerViewController: 元数据对象类型: \(metadataOutput.metadataObjectTypes)")
        print("🔍 ScannerViewController: 检测区域: \(metadataOutput.rectOfInterest)")
        
        // 延迟测试代理方法是否被调用
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
            print("🔍 ScannerViewController: 延迟测试 - 检查代理方法是否被调用")
            // 手动触发一次代理方法测试
            let mockObjects: [AVMetadataObject] = []
            if let connection = metadataOutput.connections.first {
                self.metadataOutput(metadataOutput, didOutput: mockObjects, from: connection)
            }
        }
        
        // 添加一个更直接的测试
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) {
            print("🔍 ScannerViewController: 5秒后再次测试代理方法")
            // 再次手动触发代理方法
            let mockObjects: [AVMetadataObject] = []
            if let connection = metadataOutput.connections.first {
                self.metadataOutput(metadataOutput, didOutput: mockObjects, from: connection)
            }
        }
    }
    
    private func testQRCodeDetection() {
        print("🔍 ScannerViewController: 开始测试二维码检测")
        
        // 检查相机是否正在运行
        guard let session = captureSession, session.isRunning else {
            print("❌ ScannerViewController: 相机会话未运行")
            return
        }
        
        // 检查元数据输出
        guard let metadataOutput = session.outputs.first(where: { $0 is AVCaptureMetadataOutput }) as? AVCaptureMetadataOutput else {
            print("❌ ScannerViewController: 没有找到元数据输出")
            return
        }
        
        print("🔍 ScannerViewController: 相机状态检查:")
        print("  - 会话运行: \(session.isRunning)")
        print("  - 输入数量: \(session.inputs.count)")
        print("  - 输出数量: \(session.outputs.count)")
        print("  - 元数据输出代理: \(metadataOutput.metadataObjectsDelegate != nil)")
        print("  - 检测区域: \(metadataOutput.rectOfInterest)")
        print("  - 元数据对象类型: \(metadataOutput.metadataObjectTypes)")
        
        // 检查相机权限
        let authStatus = AVCaptureDevice.authorizationStatus(for: .video)
        print("🔍 ScannerViewController: 相机权限状态: \(authStatus.rawValue)")
        
        // 检查连接状态
        if let metadataConnection = metadataOutput.connection(with: .metadata) {
            print("🔍 ScannerViewController: 元数据连接状态: 可用，启用=\(metadataConnection.isEnabled)")
        } else {
            print("❌ ScannerViewController: 元数据连接不可用")
        }
        
        print("🔍 ScannerViewController: 二维码检测测试完成")
        
        // 只在连接不可用时才模拟检测
        if metadataOutput.connection(with: .metadata) == nil {
            print("🔍 ScannerViewController: 连接不可用，尝试模拟检测")
            self.simulateQRCodeDetection()
        }
    }
    
    private func simulateQRCodeDetection() {
        print("🔍 ScannerViewController: 开始模拟二维码检测")
        
        // 检查元数据输出是否正确配置
        guard let session = captureSession,
              let metadataOutput = session.outputs.first(where: { $0 is AVCaptureMetadataOutput }) as? AVCaptureMetadataOutput else {
            print("❌ ScannerViewController: 没有找到元数据输出")
            return
        }
        
        // 检查连接状态
        let connections = metadataOutput.connections
        print("🔍 ScannerViewController: 元数据输出连接数量: \(connections.count)")
        
        for (index, connection) in connections.enumerated() {
            print("🔍 ScannerViewController: 连接 \(index): 启用=\(connection.isEnabled)")
        }
        
        // 尝试获取元数据连接
        if let metadataConnection = metadataOutput.connection(with: .metadata) {
            print("🔍 ScannerViewController: 找到元数据连接，启用状态: \(metadataConnection.isEnabled)")
            
            // 手动调用代理方法来测试
            let mockMetadataObjects: [AVMetadataObject] = []
            self.metadataOutput(metadataOutput, didOutput: mockMetadataObjects, from: metadataConnection)
        } else {
            print("❌ ScannerViewController: 无法获取元数据输出连接")
            
            // 检查所有连接类型
            for connection in connections {
                print("🔍 ScannerViewController: 检查连接类型: \(type(of: connection))")
            }
            
            // 尝试使用第一个可用连接
            if let firstConnection = connections.first {
                print("🔍 ScannerViewController: 使用第一个连接进行测试")
                let mockMetadataObjects: [AVMetadataObject] = []
                self.metadataOutput(metadataOutput, didOutput: mockMetadataObjects, from: firstConnection)
            } else {
                print("❌ ScannerViewController: 没有可用的连接")
            }
        }
        
        print("🔍 ScannerViewController: 模拟二维码检测完成")
    }
    
    private func recreateMetadataOutput() {
        guard let session = captureSession else { 
            print("❌ ScannerViewController: 没有可用的相机会话")
            return 
        }
        
        print("🔍 ScannerViewController: 开始重新创建元数据输出")
        
        // 停止会话以安全地重新配置
        let wasRunning = session.isRunning
        if wasRunning {
            session.stopRunning()
            print("🔍 ScannerViewController: 停止会话以重新配置")
        }
        
        // 移除现有的元数据输出
        if let existingOutput = session.outputs.first(where: { $0 is AVCaptureMetadataOutput }) as? AVCaptureMetadataOutput {
            session.removeOutput(existingOutput)
            print("🔍 ScannerViewController: 移除现有元数据输出")
        }
        
        // 创建新的元数据输出
        let newMetadataOutput = AVCaptureMetadataOutput()
        if session.canAddOutput(newMetadataOutput) {
            session.addOutput(newMetadataOutput)
            newMetadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
            newMetadataOutput.metadataObjectTypes = [.qr]
            newMetadataOutput.rectOfInterest = CGRect(x: 0, y: 0, width: 1, height: 1)
            print("🔍 ScannerViewController: 成功重新创建元数据输出")
            
            // 验证连接
            let connections = newMetadataOutput.connections
            print("🔍 ScannerViewController: 新元数据输出连接数量: \(connections.count)")
            
            for (index, connection) in connections.enumerated() {
                print("🔍 ScannerViewController: 新连接 \(index): 启用=\(connection.isEnabled)")
            }
            
            // 验证元数据连接
            if let metadataConnection = newMetadataOutput.connection(with: .metadata) {
                print("🔍 ScannerViewController: 新元数据连接可用，启用状态: \(metadataConnection.isEnabled)")
            } else {
                print("❌ ScannerViewController: 新元数据连接仍然不可用")
                
                // 尝试延迟验证
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    if let delayedConnection = newMetadataOutput.connection(with: .metadata) {
                        print("🔍 ScannerViewController: 延迟验证 - 元数据连接可用")
                    } else {
                        print("❌ ScannerViewController: 延迟验证 - 元数据连接仍然不可用")
                    }
                }
            }
            
            // 如果之前会话在运行，重新启动
            if wasRunning {
                DispatchQueue.global(qos: .userInitiated).async {
                    session.startRunning()
                    print("🔍 ScannerViewController: 重新启动会话")
                }
            }
        } else {
            print("❌ ScannerViewController: 无法添加新的元数据输出")
        }
    }
    
    private func debugCameraStatus() {
        guard let session = captureSession else { 
            print("🔍 ScannerViewController: 调试定时器 - 没有相机会话")
            return 
        }
        
        print("🔍 ScannerViewController: 调试定时器 - 会话运行: \(session.isRunning)")
        print("🔍 ScannerViewController: 调试定时器 - 输入数量: \(session.inputs.count)")
        print("🔍 ScannerViewController: 调试定时器 - 输出数量: \(session.outputs.count)")
        print("🔍 ScannerViewController: 调试定时器 - 已检测到的二维码数量: \(detectedCodes.count)")
        
        if let metadataOutput = session.outputs.first(where: { $0 is AVCaptureMetadataOutput }) as? AVCaptureMetadataOutput {
            print("🔍 ScannerViewController: 调试定时器 - 元数据输出代理: \(metadataOutput.metadataObjectsDelegate != nil)")
            print("🔍 ScannerViewController: 调试定时器 - 检测区域: \(metadataOutput.rectOfInterest)")
            print("🔍 ScannerViewController: 调试定时器 - 元数据对象类型: \(metadataOutput.metadataObjectTypes)")
            
            // 强制重新设置配置，确保一切正常
            metadataOutput.setMetadataObjectsDelegate(self, queue: DispatchQueue.main)
            metadataOutput.rectOfInterest = CGRect(x: 0, y: 0, width: 1, height: 1)
            metadataOutput.metadataObjectTypes = [.qr, .ean13, .ean8, .code128, .code39, .code93, .pdf417, .aztec, .dataMatrix]
            
            print("🔍 ScannerViewController: 调试定时器 - 元数据输出已配置，等待检测")
        } else {
            print("❌ ScannerViewController: 警告 - 没有找到元数据输出！")
        }
        
        // 显示已检测到的二维码
        if !detectedCodes.isEmpty {
            print("🔍 ScannerViewController: 已检测到的二维码:")
            for (index, code) in detectedCodes.enumerated() {
                print("  \(index + 1). \(code)")
            }
        }
    }
    
    deinit {
        // 使用同步方法停止会话，避免线程问题
        stopSessionSync()
        captureSession = nil
        previewLayer = nil
    }
}

// MARK: - AVCaptureMetadataOutputObjectsDelegate
extension ScannerViewController: AVCaptureMetadataOutputObjectsDelegate {
    func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        // 强制输出日志，确保方法被调用
        print("🎯 ScannerViewController: 代理方法被调用！检测到 \(metadataObjects.count) 个对象")
        
        // 直接处理所有元数据对象
        for (index, object) in metadataObjects.enumerated() {
            print("🎯 ScannerViewController: 对象 \(index): 类型=\(object.type)")
            
            // 检查是否是机器可读码对象（包括二维码、条形码等）
            if let readableCodeObject = object as? AVMetadataMachineReadableCodeObject,
               let stringValue = readableCodeObject.stringValue {
                print("🎯 ScannerViewController: 成功识别码: \(stringValue) (类型: \(object.type))")
                
                // 记录检测到的码
                if !detectedCodes.contains(stringValue) {
                    detectedCodes.append(stringValue)
                    print("🎯 ScannerViewController: 已记录码: \(stringValue)")
                }
                
                // 停止会话（同步停止，避免线程问题）
                stopSessionSync()
                
                // 震动反馈
                let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
                impactFeedback.impactOccurred()
                
                // 回调结果
                print("🎯 ScannerViewController: 调用回调，传递结果: \(stringValue)")
                onCodeScanned?(stringValue)
                return
            }
        }
        
        // 如果没有检测到二维码，记录调试信息
        if metadataObjects.isEmpty {
            print("🎯 ScannerViewController: 没有检测到任何元数据对象")
        } else {
            print("🎯 ScannerViewController: 检测到 \(metadataObjects.count) 个对象，但没有二维码")
        }
    }
}
