//
//  QQGroupSelectionView.swift
//  Feather
//
//  Created by Assistant on 2025-01-09.
//

import SwiftUI

/// QQ群选择弹窗视图
struct QQGroupSelectionView: View {
    @ObservedObject private var qqGroupService = QQGroupService.shared
    @Binding var isPresented: Bool
    @State private var selectedGroup: QQGroup?
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                if qqGroupService.isLoading {
                    // 加载状态
                    VStack(spacing: 16) {
                        ProgressView()
                            .scaleEffect(1.2)
                        Text("正在加载QQ群列表...")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorMessage = qqGroupService.errorMessage {
                    // 错误状态
                    VStack(spacing: 16) {
                        Image(systemName: "exclamationmark.triangle")
                            .font(.system(size: 48))
                            .foregroundColor(.orange)
                        
                        Text("加载失败")
                            .font(.headline)
                        
                        Text(errorMessage)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        
                        Button("重试") {
                            qqGroupService.refresh()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if qqGroupService.groups.isEmpty {
                    // 空状态
                    VStack(spacing: 16) {
                        Image(systemName: "person.3")
                            .font(.system(size: 48))
                            .foregroundColor(.gray)
                        
                        Text("暂无QQ群")
                            .font(.headline)
                        
                        Text("管理员还没有添加任何QQ群")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    // 群列表
                    List(qqGroupService.groups) { group in
                        QQGroupRowView(group: group) {
                            selectedGroup = group
                        }
                    }
                    .listStyle(PlainListStyle())
                }
            }
            .navigationTitle("选择QQ群")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("取消") {
                        isPresented = false
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("刷新") {
                        qqGroupService.refresh()
                    }
                    .disabled(qqGroupService.isLoading)
                }
            }
        }
        .onAppear {
            if qqGroupService.groups.isEmpty {
                qqGroupService.fetchGroups()
            }
        }
        .sheet(item: $selectedGroup) { group in
            QQGroupDetailView(group: group)
        }
    }
}

/// QQ群行视图
struct QQGroupRowView: View {
    let group: QQGroup
    let onTap: () -> Void
    
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                // 群图标
                ZStack {
                    RoundedRectangle(cornerRadius: 8)
                        .fill(Color.blue.opacity(0.1))
                        .frame(width: 50, height: 50)
                    
                    Image(systemName: "person.3.fill")
                        .font(.system(size: 24))
                        .foregroundColor(.blue)
                }
                
                // 群信息
                VStack(alignment: .leading, spacing: 4) {
                    Text(group.name)
                        .font(.headline)
                        .foregroundColor(.primary)
                        .lineLimit(1)
                    
                    Text("群号: \(group.groupId)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    if let description = group.description, !description.isEmpty {
                        Text(description)
                            .font(.caption)
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                    }
                }
                
                Spacer()
                
                // 箭头
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.vertical, 8)
        }
        .buttonStyle(PlainButtonStyle())
    }
}

/// QQ群详情视图
struct QQGroupDetailView: View {
    let group: QQGroup
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack(spacing: 24) {
                // 群信息卡片
                VStack(spacing: 16) {
                    // 群图标
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color.blue.opacity(0.1))
                            .frame(width: 80, height: 80)
                        
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 40))
                            .foregroundColor(.blue)
                    }
                    
                    // 群名称
                    Text(group.name)
                        .font(.title2)
                        .fontWeight(.semibold)
                        .multilineTextAlignment(.center)
                    
                    // 群号
                    Text("群号: \(group.groupId)")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                    
                    // 群描述
                    if let description = group.description, !description.isEmpty {
                        Text(description)
                            .font(.body)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                    }
                }
                .padding()
                .background(Color(.secondarySystemGroupedBackground))
                .cornerRadius(12)
                
                // 二维码（如果有）
                if let qrCode = group.qrCode, !qrCode.isEmpty {
                    VStack(spacing: 12) {
                        Text("扫码加入群聊")
                            .font(.headline)
                        
                        if qrCode.hasPrefix("http") {
                            // 网络图片
                            AsyncImage(url: URL(string: qrCode)) { image in
                                image
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                            } placeholder: {
                                ProgressView()
                            }
                            .frame(width: 200, height: 200)
                            .cornerRadius(8)
                        } else {
                            // Base64图片
                            if let data = Data(base64Encoded: qrCode),
                               let uiImage = UIImage(data: data) {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .aspectRatio(contentMode: .fit)
                                    .frame(width: 200, height: 200)
                                    .cornerRadius(8)
                            }
                        }
                    }
                }
                
                // 操作按钮
                VStack(spacing: 12) {
                    // 优先使用群链接
                    if let groupUrl = group.groupUrl, !groupUrl.isEmpty {
                        Button("打开QQ群链接") {
                            openQQGroupURL(groupUrl)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    } else {
                        Button("打开QQ加入群聊") {
                            openQQGroup()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                    }
                    
                    Button("复制群号") {
                        copyGroupId()
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                }
                
                Spacer()
            }
            .padding()
            .navigationTitle("QQ群详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") {
                        dismiss()
                    }
                }
            }
        }
    }
    
    private func openQQGroupURL(_ urlString: String) {
        if let url = URL(string: urlString) {
            UIApplication.shared.open(url)
        }
    }
    
    private func openQQGroup() {
        // 尝试打开QQ应用
        let qqURL = URL(string: "mqqapi://card/show_pslcard?src_type=internal&version=1&uin=\(group.groupId)&card_type=group&source=external")
        
        if let qqURL = qqURL, UIApplication.shared.canOpenURL(qqURL) {
            UIApplication.shared.open(qqURL)
        } else {
            // 如果无法打开QQ，则复制群号
            copyGroupId()
        }
    }
    
    private func copyGroupId() {
        UIPasteboard.general.string = group.groupId
        
        // 显示复制成功提示
        let alert = UIAlertController(
            title: "已复制群号",
            message: "群号 \(group.groupId) 已复制到剪贴板",
            preferredStyle: .alert
        )
        alert.addAction(UIAlertAction(title: "确定", style: .default))
        
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            window.rootViewController?.present(alert, animated: true)
        }
    }
}

#Preview {
    QQGroupSelectionView(isPresented: .constant(true))
}
