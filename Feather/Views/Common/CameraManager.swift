//
//  CameraManager.swift
//  Feather
//
//  Created by AI Assistant on 2025-01-27.
//

import AVFoundation
import UIKit

/// 全局相机管理器，类似微信/QQ的预加载机制
class CameraManager: ObservableObject {
    static let shared = CameraManager()
    
    @Published var isCameraAvailable = false
    @Published var isInitialized = false
    
    private var captureSession: AVCaptureSession?
    private var isSessionRunning = false
    
    private init() {
        // 在应用启动时预检查相机权限
        checkCameraAvailability()
    }
    
    /// 检查相机可用性
    private func checkCameraAvailability() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            isCameraAvailable = true
            preloadCamera()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    self?.isCameraAvailable = granted
                    if granted {
                        self?.preloadCamera()
                    }
                }
            }
        case .denied, .restricted:
            isCameraAvailable = false
        @unknown default:
            isCameraAvailable = false
        }
    }
    
    /// 预加载相机配置，类似微信/QQ
    private func preloadCamera() {
        guard !isInitialized else { return }
        
        let session = AVCaptureSession()
        
        // 使用快速预设
        if session.canSetSessionPreset(.medium) {
            session.sessionPreset = .medium
        }
        
        // 获取后置摄像头
        guard let videoDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let videoDeviceInput = try? AVCaptureDeviceInput(device: videoDevice),
              session.canAddInput(videoDeviceInput) else {
            return
        }
        
        session.addInput(videoDeviceInput)
        
        // 设置元数据输出
        let metadataOutput = AVCaptureMetadataOutput()
        guard session.canAddOutput(metadataOutput) else {
            return
        }
        
        session.addOutput(metadataOutput)
        // 支持更多类型的二维码，提高检测率
        metadataOutput.metadataObjectTypes = [.qr, .ean13, .ean8, .code128, .code39, .code93, .pdf417, .aztec, .dataMatrix]
        
        // 确保元数据输出正确配置
        metadataOutput.rectOfInterest = CGRect(x: 0, y: 0, width: 1, height: 1)
        
        self.captureSession = session
        self.isInitialized = true
        
        print("📷 CameraManager: 相机预加载完成，元数据输出已配置")
        print("📷 CameraManager: 元数据对象类型: \(metadataOutput.metadataObjectTypes)")
        print("📷 CameraManager: 检测区域: \(metadataOutput.rectOfInterest)")
    }
    
    /// 获取预配置的会话
    func getPreloadedSession() -> AVCaptureSession? {
        return captureSession
    }
    
    /// 启动相机
    func startCamera() {
        guard let session = captureSession else { 
            print("📷 CameraManager: 没有可用的相机会话")
            return 
        }
        
        print("📷 CameraManager: 启动相机，当前状态: \(isSessionRunning)")
        
        // 避免重复启动
        if session.isRunning {
            print("📷 CameraManager: 相机会话已在运行，跳过启动")
            return
        }
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            session.startRunning()
            print("📷 CameraManager: 相机会话已启动")
            DispatchQueue.main.async {
                self?.isSessionRunning = true
            }
        }
    }
    
    /// 停止相机
    func stopCamera() {
        guard let session = captureSession else { return }
        
        print("📷 CameraManager: 停止相机，当前状态: \(isSessionRunning)")
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            if session.isRunning {
                session.stopRunning()
                print("📷 CameraManager: 相机会话已停止")
            }
            DispatchQueue.main.async {
                self?.isSessionRunning = false
            }
        }
    }
    
    /// 重置相机状态
    func resetCamera() {
        print("📷 CameraManager: 重置相机状态")
        isSessionRunning = false
        isInitialized = false
        captureSession = nil
        preloadCamera()
    }
}
