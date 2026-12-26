//
//  QQGroupBottomSheetView.swift
//  Feather
//
//  Created by Assistant on 2025-01-09.
//

import SwiftUI

/// QQ群选择底部弹窗视图
struct QQGroupBottomSheetView: View {
    @Binding var isPresented: Bool
    @ObservedObject private var socialLinkService = SocialLinkService.shared
    @State private var showGroupList = false
    
    var body: some View {
        ZStack {
            // 背景遮罩
            Color.black.opacity(0.3)
                .ignoresSafeArea()
                .onTapGesture {
                    isPresented = false
                }
            
            // 底部弹窗内容 - 完全覆盖底部导航栏
            VStack {
                Spacer() // 将弹窗推到屏幕底部
                
                VStack(spacing: 0) {
                    // 顶部圆角指示器
                    RoundedRectangle(cornerRadius: 2.5)
                        .fill(Color.secondary.opacity(0.3))
                        .frame(width: 36, height: 5)
                        .padding(.top, 8)
                        .padding(.bottom, 16)
                    
                    // 弹窗内容
                    VStack(spacing: 0) {
                    // 加入QQ交流群按钮
                    Button(action: {
                        // 打开QQ群选择页面
                        isPresented = false
                        // 显示QQ群选择弹窗
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            showGroupList = true
                        }
                    }) {
                            HStack {
                                Spacer()
                                Text("加入QQ交流群")
                                    .font(.system(size: 17, weight: .regular))
                                    .foregroundColor(.primary)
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
                        
                    // 显示所有QQ群（从SocialLinkService中筛选type为qq_group的链接）
                    ForEach(socialLinkService.links.filter { $0.type == "qq_group" }) { link in
                        Button(action: {
                            // 打开QQ群链接
                            isPresented = false
                            UIApplication.open(link.url)
                        }) {
                            HStack {
                                Spacer()
                                Text(link.name)
                                    .font(.system(size: 17, weight: .regular))
                                    .foregroundColor(.accentColor)
                                Spacer()
                            }
                            .frame(height: 50)
                            .background(Color(.systemBackground))
                        }
                        .buttonStyle(PlainButtonStyle())
                        
                        // 分割线（除了最后一个）
                        if link.id != socialLinkService.links.filter { $0.type == "qq_group" }.last?.id {
                            Rectangle()
                                .fill(Color(.separator))
                                .frame(height: 0.5)
                        }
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
                    }
                    .background(Color(.systemBackground))
                    .cornerRadius(12, corners: [.topLeft, .topRight])
                    
                    // 底部安全区域 - 完全覆盖底部导航栏
                    Color(.systemBackground)
                        .frame(height: 83) // 底部导航栏高度 + 安全区域高度
                }
            }
        }
        .ignoresSafeArea()
        .onAppear {
            if socialLinkService.links.isEmpty {
                socialLinkService.fetchLinks()
            }
        }
        .overlay(
            Group {
                if showGroupList {
                    QQGroupListBottomSheetView(isPresented: $showGroupList)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                        .animation(.easeInOut(duration: 0.3), value: showGroupList)
                }
            }
        )
    }
}


#Preview {
    QQGroupBottomSheetView(isPresented: .constant(true))
}
