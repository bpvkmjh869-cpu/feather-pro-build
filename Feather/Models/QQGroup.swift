//
//  QQGroup.swift
//  Feather
//
//  Created by Assistant on 2025-01-09.
//

import Foundation

/// QQ群数据模型
struct QQGroup: Codable, Identifiable {
    let id: Int
    let name: String
    let groupId: String
    let qrCode: String?
    let groupUrl: String?
    let description: String?
    let isActive: Bool?
    let sortOrder: Int
    let createdAt: String?
    let updatedAt: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case name
        case groupId = "groupId"
        case qrCode = "qrCode"
        case groupUrl = "groupUrl"
        case description
        case isActive = "isActive"
        case sortOrder = "sortOrder"
        case createdAt = "createdAt"
        case updatedAt = "updatedAt"
    }
}

/// QQ群API响应模型
struct QQGroupsResponse: Codable {
    let success: Bool
    let data: [QQGroup]
    let message: String?
}
