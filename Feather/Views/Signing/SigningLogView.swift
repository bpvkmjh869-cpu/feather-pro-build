//
//  SigningLogView.swift
//  Feather
//
//  Created by samara on 14.04.2025.
//

import SwiftUI
import NimbleViews
import IDeviceSwift
import Zip

// MARK: - View
struct SigningLogView: View {
    @Environment(\.dismiss) var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @StateObject private var signingLogManager = SigningLogManager.shared
    
    let app: AppInfoPresentable
    let options: Options
    let icon: UIImage?
    let certificate: CertificatePair?
    
    @State private var isSigningCompleted = false
    @State private var signingError: Error?
    @State private var signedApp: AppInfoPresentable?
    @State private var _selectedInstallAppPresenting: AnyApp?
    
    var body: some View {
        ZStack {
            Color(.systemBackground)
                .ignoresSafeArea(.all)
            
            VStack(spacing: 0) {
                
                // 系统信息
                _systemInfoSection()
                
                // 应用信息
                _appInfoSection()
                
                // 执行日志
                _logSection()
                
                Spacer()
                
                // 底部操作按钮 - 始终显示
                _bottomButtons()
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
        }
        // 移除悬浮圆圈，改为后台安装
        .onAppear {
            _startSigning()
        }
        .sheet(item: $_selectedInstallAppPresenting) { app in
            InstallPreviewView(app: app.base, isSharing: app.archive)
                .presentationDetents([.height(200)])
                .presentationDragIndicator(.hidden)
        }
        .navigationBarHidden(true)
        .safeAreaInset(edge: .top) { _topBar() }
    }
    
    // MARK: - Top Bar  
    @ViewBuilder
    private func _topBar() -> some View {
        ZStack {
            (colorScheme == .dark ? Color(.systemGray6) : Color(red: 0.25, green: 0.77, blue: 0.97)).ignoresSafeArea(edges: .top)
            // Centered title
            Text("签名")
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 16)
            // Leading/back button overlay
            HStack {
                Button { 
                    dismiss()
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                Spacer()
            }
            .padding(.horizontal, 16)
        }
        .frame(height: 56)
    }
    
    
    // MARK: - System Info Section
    @ViewBuilder
    private func _systemInfoSection() -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("===== System =====")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
            
            Text("\(Bundle.main.name)·V\(Bundle.main.version)")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.primary)
            
            Text(UIDevice.current.name)
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.primary)
            
            Text("iPhone iOS \(UIDevice.current.systemVersion)")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 16)
    }
    
    // MARK: - App Info Section
    @ViewBuilder
    private func _appInfoSection() -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("===== App Info =====")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.secondary)
            
            // 使用修改后的应用名称，如果没有修改则使用原始名称
            Text("AppName: \(options.appName ?? app.name ?? "Unknown")")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.primary)
            
            // 使用修改后的应用标识符，如果没有修改则使用原始标识符
            Text("BundleId: \(options.appIdentifier ?? app.identifier ?? "Unknown")")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.primary)
            
            // 使用修改后的应用版本，如果没有修改则使用原始版本
            Text("Version: \(options.appVersion ?? app.version ?? "Unknown")")
                .font(.system(.caption, design: .monospaced))
                .foregroundColor(.primary)
            
            if let cert = certificate {
                Text("Cert: \(cert.nickname ?? "Unknown Certificate")")
                    .font(.system(.caption, design: .monospaced))
                    .foregroundColor(.primary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.bottom, 16)
    }
    
    // MARK: - Log Section
    @ViewBuilder
    private func _logSection() -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(signingLogManager.logs, id: \.id) { logEntry in
                        HStack(alignment: .top, spacing: 8) {
                            Text(logEntry.timestamp)
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(.secondary)
                                .frame(width: 60, alignment: .leading)
                            
                            Text(logEntry.message)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundColor(logEntry.isError ? .red : .primary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.vertical, 1)
                    }
                    
                    // 分隔线
                    if !signingLogManager.logs.isEmpty {
                        Text("============")
                            .font(.system(.caption, design: .monospaced))
                            .foregroundColor(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.top, 8)
                    }
                }
                .padding(.horizontal, 8)
            }
            .frame(maxHeight: 400)
            .background(Color(.systemGray6))
            .cornerRadius(8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    
    // MARK: - Bottom Buttons
    @ViewBuilder
    private func _bottomButtons() -> some View {
        HStack(spacing: 16) {
            // 安装按钮
            Button {
                _installApp()
            } label: {
                Text(_getInstallButtonText())
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(_getInstallButtonColor())
                    .cornerRadius(8)
            }
            .disabled(_isInstallButtonDisabled())
            
            // 退出按钮
            Button {
                // 发送退出通知，返回应用页面，并关闭弹窗
                print("🔄 SigningLogView: 发送退出通知并关闭弹窗")
                NotificationCenter.default.post(name: Notification.Name("Feather.exitToApp"), object: nil)
                // 清除安装状态，防止自动弹出安装弹窗
                NotificationCenter.default.post(name: Notification.Name("Feather.clearInstallState"), object: nil)
                // 关闭所有弹窗
                DispatchQueue.main.async {
                    if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
                       let window = windowScene.windows.first {
                        window.rootViewController?.dismiss(animated: true, completion: nil)
                    }
                }
            } label: {
                Text("退出")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.white)
                    .frame(maxWidth: .infinity)
                    .frame(height: 44)
                    .background(Color.red)
                    .cornerRadius(8)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 16)
    }
    
    // MARK: - Button State Helpers
    private func _getInstallButtonText() -> String {
        if signingError != nil {
            return "正在签名中"
        } else if isSigningCompleted {
            return "安装"
        } else {
            return "正在签名中"
        }
    }
    
    private func _getInstallButtonColor() -> Color {
        if signingError != nil {
            return Color.gray
        } else if isSigningCompleted {
            return Color.blue
        } else {
            return Color.gray
        }
    }
    
    private func _isInstallButtonDisabled() -> Bool {
        return signingError != nil || !isSigningCompleted
    }
    
    // MARK: - Signing Process
    private func _startSigning() {
        signingLogManager.clearLogs()
        signingLogManager.addLog("创建缓存文件夹")
        
        // 开始签名过程
        FR.signPackageFileWithLogs(
            app,
            using: options,
            icon: icon,
            certificate: certificate,
            logManager: signingLogManager
        ) { error, signedPath, signedUUID in
            DispatchQueue.main.async {
                if let error = error {
                    signingLogManager.addLog("签名失败: \(error.localizedDescription)", isError: true)
                    signingError = error
                } else {
                    signingLogManager.addLog("签名成功")
                    isSigningCompleted = true
                    
                    if let signedUUID = signedUUID {
                        signingLogManager.addLog("✅ 签名后UUID: \(signedUUID)")
                        
                        // 创建临时应用对象，使用签名后的UUID
                        let tempApp = TempAppInfo(
                            uuid: signedUUID,
                            icon: app.icon,
                            appDirectory: FileManager.default.signed(signedUUID),
                            isSigned: true  // 标记为已签名应用
                        )
                        
                        if let appUrl = Storage.shared.getAppDirectory(for: tempApp) {
                            signingLogManager.addLog("✅ 签名后应用路径: \(appUrl.path)")
                            signedApp = SignedAppInfo(
                                originalApp: app,
                                signedPath: appUrl.path,
                                options: options,
                                signedUUID: signedUUID
                            )
                        } else {
                            signingLogManager.addLog("❌ 无法获取签名后的应用路径", isError: true)
                        }
                    } else {
                        signingLogManager.addLog("❌ 未获取到签名后的UUID", isError: true)
                    }
                }
            }
        }
    }
    
    // MARK: - Install App
    private func _installApp() {
        // 检查是否有签名后的应用
        guard let signedApp = signedApp else {
            signingLogManager.addLog("没有可用的签名后应用，请先完成签名", isError: true)
            return
        }
        
        // 添加安装日志，使用修改后的应用名称
        signingLogManager.addLog("尝试安装: \(options.appName ?? app.name ?? "未知应用")")
        
        // 显示安装预览页面
        _selectedInstallAppPresenting = AnyApp(base: signedApp ?? app)
        signingLogManager.addLog("显示安装预览页面")
        
        // 确保使用签名后的应用进行安装
        signingLogManager.addLog("使用签名后的应用进行安装")
    }
}

// MARK: - Signing Log Manager
class SigningLogManager: ObservableObject {
    static let shared = SigningLogManager()
    
    @Published var logs: [LogEntry] = []
    
    private init() {}
    
    func addLog(_ message: String, isError: Bool = false) {
        let timestamp = DateFormatter.logTimestamp.string(from: Date())
        let logEntry = LogEntry(
            id: UUID().uuidString,
            timestamp: timestamp,
            message: message,
            isError: isError
        )
        
        DispatchQueue.main.async {
            self.logs.append(logEntry)
        }
    }
    
    func clearLogs() {
        DispatchQueue.main.async {
            self.logs.removeAll()
        }
    }
}

// MARK: - Log Entry
struct LogEntry: Identifiable {
    let id: String
    let timestamp: String
    let message: String
    let isError: Bool
}

// MARK: - Signed App Info
struct SignedAppInfo: AppInfoPresentable {
    let originalApp: AppInfoPresentable
    let signedPath: String
    let options: Options
    let signedUUID: String  // 签名后应用的真实UUID
    
    var name: String? { options.appName ?? originalApp.name }
    var identifier: String? { options.appIdentifier ?? originalApp.identifier }
    var version: String? { options.appVersion ?? originalApp.version }
    var date: Date? { originalApp.date }
    var icon: String? { originalApp.icon }
    var uuid: String? { signedUUID }  // 使用签名后的UUID
    var isSigned: Bool { true }
    var source: URL? { 
        return URL(fileURLWithPath: signedPath)
    }
}

// MARK: - Date Formatter Extension
extension DateFormatter {
    static let logTimestamp: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()
}


