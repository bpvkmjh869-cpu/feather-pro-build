//
//  AgreementView.swift
//  Feather
//
//  Created by Assistant on 2025-01-27.
//

import SwiftUI

struct AgreementView: View {
    @ObservedObject var agreementManager: AgreementManager
    
    @Environment(\.colorScheme) var colorScheme
    
    // 动态计算顶部栏高度
    private var _topBarHeight: CGFloat {
        let baseHeight: CGFloat = 44 // 基础高度（减少一些）
        
        // 获取安全区域顶部高度
        let safeAreaTop: CGFloat
        if let windowScene = UIApplication.shared.connectedScenes.first as? UIWindowScene,
           let window = windowScene.windows.first {
            safeAreaTop = window.safeAreaInsets.top
        } else {
            safeAreaTop = 0
        }
        
        // 根据安全区域顶部高度判断设备类型
        if safeAreaTop >= 44 { // 灵动岛设备 (iPhone 14 Pro系列及以上)
            return baseHeight + safeAreaTop + 4
        } else if safeAreaTop >= 20 { // 刘海屏设备 (iPhone X系列到iPhone 13系列)
            return baseHeight + safeAreaTop + 2
        } else { // 传统设备 (iPhone 8及以下)
            return baseHeight + 20
        }
    }
    
    var body: some View {
        VStack(spacing: 0) {
            // 顶部栏 - 动态高度适配刘海屏
            ZStack {
                // 背景色 - 与app其他页面一致
                (colorScheme == .dark ? Color(.systemGray6) : Color(red: 0.25, green: 0.77, blue: 0.97))
                    .ignoresSafeArea(edges: .top)
                
                VStack(spacing: 0) {
                    // 上方留白区域（适配状态栏）
                    Spacer()
                    
                    // 下方内容区域：标题和按钮
                    ZStack {
                        // 标题居中
                        Text(AgreementContent.title)
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundColor(.white)
                        
                        // 右侧同意按钮
                        HStack {
                            Spacer()
                            Button("同意") {
                                agreementManager.agreeToTerms()
                            }
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.white)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .background(Color.white.opacity(0.2))
                            .cornerRadius(8)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 12)
                }
            }
            .frame(height: _topBarHeight)
            
            // 协议内容
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    // 主标题
                    Text(AgreementContent.mainTitle)
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 20)
                        .padding(.bottom, 8)
                    
                    // 问候语
                    Text(AgreementContent.greeting)
                        .font(.body)
                        .foregroundColor(.primary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.bottom, 20)
                    
                    // 协议内容
                    Text(AgreementContent.content)
                        .font(.system(size: 15))
                        .foregroundColor(.primary)
                        .lineSpacing(2)
                        .multilineTextAlignment(.leading)
                        .padding(.bottom, 20)
                }
                .padding(.horizontal, 16)
            }
        }
        .background(Color(.systemBackground))
        .ignoresSafeArea(.all, edges: .all)
    }
}

// MARK: - 预览
struct AgreementView_Previews: PreviewProvider {
    static var previews: some View {
        AgreementView(agreementManager: AgreementManager.shared)
    }
}
