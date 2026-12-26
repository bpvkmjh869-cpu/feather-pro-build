//
//  SocialLink.swift
//  Feather
//
//  Created by Assistant on 2025-01-09.
//

import Foundation

/// 社交链接数据模型
struct SocialLink: Codable, Identifiable {
    let id: Int
    let type: String
    let name: String
    let url: String
    let description: String?
    let icon: String?
    let color: String?
    let sortOrder: Int?
    let createdAt: String?
    let updatedAt: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case type
        case name
        case url
        case description
        case icon
        case color
        case sortOrder = "sort_order"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
}

/// 社交链接API响应模型
struct SocialLinksResponse: Codable {
    let success: Bool
    let data: [SocialLink]
    let message: String?
}
