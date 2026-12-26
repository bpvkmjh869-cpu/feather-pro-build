//
//  DeviceInfoCardView.swift
//  Feather
//
//  Created by Assistant on 07.09.2025.
//

import SwiftUI
import NimbleViews
import UIKit
import IDeviceSwift

struct DeviceInfoCardView: View {
    @State private var deviceInfo: DeviceInfo = DeviceInfo()
    @State private var _didCopyUDID: Bool = false
    @State private var _isFetchingUDID: Bool = false
    
    var body: some View {
        Section {
            VStack(spacing: 4) {
                // 设备型号和iOS版本在同一行
                HStack {
                    Text("\(deviceInfo.deviceModel) · iOS \(deviceInfo.iosVersion)")
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                    Spacer()
                }
                
                // 设备UDID在下面一行
                if deviceInfo.udid.isEmpty {
                    // 没有UDID时显示获取按钮
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("设备 UDID")
                                .font(.caption2)
                                .fontWeight(.medium)
                                .foregroundColor(.secondary)
                            
                            Text("未获取设备UDID")
                                .font(.caption)
                                .fontWeight(.regular)
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        Button {
                            _openUDIDProfile()
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.down.circle")
                                    .font(.caption)
                                Text("获取设备UDID")
                                    .font(.caption)
                                    .fontWeight(.medium)
                            }
                            .foregroundColor(.accentColor)
                        }
                        .buttonStyle(.plain)
                    }
                } else {
                    // 有UDID时显示UDID和操作按钮
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("设备 UDID")
                                .font(.caption2)
                                .fontWeight(.medium)
                                .foregroundColor(.secondary)
                            
                            Text(deviceInfo.udid)
                                .font(.caption)
                                .fontWeight(.regular)
                                .foregroundColor(.primary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        
                        Spacer()
                        
                        // 复制按钮
                        Button {
                            _copyUDID()
                        } label: {
                            Image(systemName: _didCopyUDID ? "checkmark.circle.fill" : "doc.on.doc")
                                .font(.caption)
                                .foregroundColor(_didCopyUDID ? .green : .accentColor)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.vertical, 4)
        }
        .onAppear {
            _loadDeviceInfo()
        }
    }
    
    
    private func _loadDeviceInfo() {
        deviceInfo = DeviceInfo()
        NotificationCenter.default.addObserver(forName: .deviceUDIDUpdated, object: nil, queue: .main) { _ in
            deviceInfo = DeviceInfo()
        }
    }
    
    private func _copyUDID() {
        UIPasteboard.general.string = deviceInfo.udid
        _didCopyUDID = true
        let generator = UINotificationFeedbackGenerator()
        generator.notificationOccurred(.success)
    }

    private func _openUDIDProfile() {
        _isFetchingUDID = true
        // 直接跳转 Safari 打开获取页下载描述文件，不再弹任何说明/询问
        UDIDAcquisitionService.shared.start()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            _isFetchingUDID = false
        }
    }
    
}

struct DeviceInfo {
    let deviceModel: String
    let iosVersion: String
    let udid: String
    
    init() {
        // 获取设备型号
        self.deviceModel = MobileGestalt().getStringForName("PhysicalHardwareNameString") ?? "Unknown Device"
        
        // 获取 iOS 版本
        self.iosVersion = UIDevice.current.systemVersion
        
        // 获取真实设备UDID
        self.udid = Self._getRealDeviceUDID()
    }
    
    private static func _getRealDeviceUDID() -> String {
        return UDIDManager.shared.getDeviceUDID()
    }
}

#Preview {
    DeviceInfoCardView()
}
