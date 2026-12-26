//
//  QQGroupListBottomSheetView.swift
//  Feather
//
//  Created by Assistant on 2025-01-09.
//

import SwiftUI

/// QQ群列表底部弹窗视图
struct QQGroupListBottomSheetView: View {
    @Binding var isPresented: Bool
    @ObservedObject private var qqGroupService = QQGroupService.shared
    @State private var selectedGroup: QQGroup?
    
    var body: some View {
        ZStack {
            // 背景遮罩
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture {
                    isPresented = false
                }
            
            // 底部弹窗内容
            VStack {
                Spacer() // 将弹窗推到屏幕底部
                
                VStack(spacing: 0) {
                    // 顶部圆角指示器
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(Color.secondary.opacity(0.3))
                        .frame(width: 36, height: 5)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                    
                    // 标题
                    Text("选择QQ群")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.primary)
                        .padding(.bottom, 16)
                    
                    // QQ群列表
                    if qqGroupService.isLoading {
                        VStack(spacing: 16) {
                            ProgressView()
                                .scaleEffect(1.2)
                            Text("正在加载QQ群列表...")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .frame(height: 200)
                    } else if let errorMessage = qqGroupService.errorMessage {
                        VStack(spacing: 16) {
                            Image(systemName: "exclamationmark.triangle")
                                .font(.system(size: 32))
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
                        .frame(height: 200)
                    } else if qqGroupService.groups.isEmpty {
                        VStack(spacing: 16) {
                            Image(systemName: "person.3")
                                .font(.system(size: 32))
                                .foregroundColor(.gray)
                            
                            Text("暂无QQ群")
                                .font(.headline)
                            
                            Text("管理员还没有添加任何QQ群")
                                .font(.subheadline)
                                .foregroundColor(.secondary)
                        }
                        .frame(height: 200)
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(qqGroupService.groups) { group in
                                    QQGroupRowView(group: group) {
                                        selectedGroup = group
                                    }
                                }
                            }
                        }
                        .frame(maxHeight: 300)
                    }
                    
                    // 取消按钮
                    Button(action: {
                        isPresented = false
                    }) {
                        HStack {
                            Spacer()
                            Text("取消")
                                .font(.system(size: 17, weight: .regular))
                                .foregroundColor(.accentColor)
                            Spacer()
                        }
                        .frame(height: 50)
                        .background(Color(.systemBackground))
                    }
                    .buttonStyle(PlainButtonStyle())
                    
                    // 分割线
                    Rectangle()
                        .fill(Color(.separator))
                        .frame(height: 0.5)
                }
                .background(Color(.systemBackground))
                .cornerRadius(12, corners: [.topLeft, .topRight])
                
                // 底部安全区域
                Color(.systemBackground)
                    .frame(height: 83) // 底部导航栏高度 + 安全区域高度
            }
        }
        .ignoresSafeArea()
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


#Preview {
    QQGroupListBottomSheetView(isPresented: .constant(true))
}
