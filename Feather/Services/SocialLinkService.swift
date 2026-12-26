//
//  SocialLinkService.swift
//  Feather
//
//  Created by Assistant on 2025-01-09.
//

import Foundation
import Combine

/// 社交链接服务类
class SocialLinkService: ObservableObject {
    static let shared = SocialLinkService()
    
    @Published var links: [SocialLink] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private init() {}
    
    /// 获取社交链接列表
    func fetchLinks() {
        isLoading = true
        errorMessage = nil
        
        guard let url = URL(string: "\(APIConfig.baseURL)\(APIConfig.apiPrefix)/public/system-social-links") else {
            DispatchQueue.main.async {
                self.isLoading = false
                self.errorMessage = "无效的API地址"
            }
            return
        }
        
        print("🔗 [SocialLinkService] 正在获取社交链接列表: \(url.absoluteString)")
        
        URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
            DispatchQueue.main.async {
                self?.isLoading = false
                
                if let error = error {
                    print("❌ [SocialLinkService] 网络错误: \(error.localizedDescription)")
                    self?.errorMessage = "网络错误: \(error.localizedDescription)"
                    return
                }
                
                guard let data = data else {
                    print("❌ [SocialLinkService] 没有返回数据")
                    self?.errorMessage = "没有返回数据"
                    return
                }
                
                do {
                    let response = try JSONDecoder().decode(SocialLinksResponse.self, from: data)
                    if response.success {
                        print("✅ [SocialLinkService] 成功获取 \(response.data.count) 个社交链接")
                        self?.links = response.data
                        self?.errorMessage = nil
                    } else {
                        print("❌ [SocialLinkService] API返回错误: \(response.message ?? "未知错误")")
                        self?.errorMessage = response.message ?? "获取社交链接失败"
                    }
                } catch {
                    print("❌ [SocialLinkService] 解析JSON失败: \(error.localizedDescription)")
                    self?.errorMessage = "数据解析失败"
                }
            }
        }.resume()
    }
    
    /// 刷新数据
    func refresh() {
        fetchLinks()
    }
    
    /// 根据类型获取链接
    func getLinkByType(_ type: String) -> SocialLink? {
        return links.first { $0.type == type }
    }
}
