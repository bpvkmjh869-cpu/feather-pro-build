//
//  QQGroupService.swift
//  Feather
//
//  Created by Assistant on 2025-01-09.
//

import Foundation
import Combine

/// QQ群服务类
class QQGroupService: ObservableObject {
    static let shared = QQGroupService()
    
    @Published var groups: [QQGroup] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private init() {}
    
    /// 获取QQ群列表
    func fetchGroups() {
        isLoading = true
        errorMessage = nil
        
        guard let url = URL(string: "\(APIConfig.baseURL)\(APIConfig.apiPrefix)/public/qq-groups") else {
            DispatchQueue.main.async {
                self.isLoading = false
                self.errorMessage = "无效的API地址"
            }
            return
        }
        
        print("🔗 [QQGroupService] 正在获取QQ群列表: \(url.absoluteString)")
        
        URLSession.shared.dataTask(with: url) { [weak self] data, response, error in
            DispatchQueue.main.async {
                self?.isLoading = false
                
                if let error = error {
                    print("❌ [QQGroupService] 网络错误: \(error.localizedDescription)")
                    self?.errorMessage = "网络错误: \(error.localizedDescription)"
                    return
                }
                
                guard let data = data else {
                    print("❌ [QQGroupService] 没有返回数据")
                    self?.errorMessage = "没有返回数据"
                    return
                }
                
                do {
                    let response = try JSONDecoder().decode(QQGroupsResponse.self, from: data)
                    if response.success {
                        print("✅ [QQGroupService] 成功获取 \(response.data.count) 个QQ群")
                        self?.groups = response.data
                        self?.errorMessage = nil
                    } else {
                        print("❌ [QQGroupService] API返回错误: \(response.message ?? "未知错误")")
                        self?.errorMessage = response.message ?? "获取QQ群失败"
                    }
                } catch {
                    print("❌ [QQGroupService] 解析JSON失败: \(error.localizedDescription)")
                    self?.errorMessage = "数据解析失败"
                }
            }
        }.resume()
    }
    
    /// 刷新数据
    func refresh() {
        fetchGroups()
    }
}
