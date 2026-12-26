//
//  Announcement.swift
//  Feather
//
//  Created by Assistant on 2025-01-09.
//

import Foundation

// MARK: - 公告数据模型
struct Announcement: Codable, Identifiable {
    let id: String
    let title: String
    let content: String
    let contentType: ContentType
    let htmlContent: String?
    let imageUrl: String?
    let type: AnnouncementType
    let priority: Int
    let displayMode: DisplayMode
    let displayInterval: Int? // 显示间隔（小时），null表示只显示一次
    let startDate: String?
    let endDate: String?
    let isActive: Bool
    let isEditable: Bool
    let createdAt: String
    let updatedAt: String
    
    enum CodingKeys: String, CodingKey {
        case id, title, content, type, priority
        case displayMode = "display_mode"
        case displayInterval = "display_interval"
        case startDate = "start_date"
        case endDate = "end_date"
        case isActive = "is_active"
        case isEditable = "is_editable"
        case contentType = "content_type"
        case htmlContent = "html_content"
        case imageUrl = "image_url"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
    
    // 自定义初始化器，用于预览和测试
    init(id: String, title: String, content: String, contentType: ContentType, htmlContent: String?, imageUrl: String?, type: AnnouncementType, priority: Int, displayMode: DisplayMode, displayInterval: Int?, startDate: String?, endDate: String?, isActive: Bool, isEditable: Bool, createdAt: String, updatedAt: String) {
        self.id = id
        self.title = title
        self.content = content
        self.contentType = contentType
        self.htmlContent = htmlContent
        self.imageUrl = imageUrl
        self.type = type
        self.priority = priority
        self.displayMode = displayMode
        self.displayInterval = displayInterval
        self.startDate = startDate
        self.endDate = endDate
        self.isActive = isActive
        self.isEditable = isEditable
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
    
    // 自定义解码器，处理数字到布尔值的转换
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        // 处理id字段，可能是数字或字符串
        if let idValue = try? container.decode(Int.self, forKey: .id) {
            id = String(idValue)
        } else {
            id = try container.decode(String.self, forKey: .id)
        }
        title = try container.decode(String.self, forKey: .title)
        content = try container.decode(String.self, forKey: .content)
        contentType = try container.decode(ContentType.self, forKey: .contentType)
        htmlContent = try container.decodeIfPresent(String.self, forKey: .htmlContent)
        imageUrl = try container.decodeIfPresent(String.self, forKey: .imageUrl)
        type = try container.decode(AnnouncementType.self, forKey: .type)
        priority = try container.decode(Int.self, forKey: .priority)
        displayMode = try container.decode(DisplayMode.self, forKey: .displayMode)
        displayInterval = try container.decodeIfPresent(Int.self, forKey: .displayInterval)
        startDate = try container.decodeIfPresent(String.self, forKey: .startDate)
        endDate = try container.decodeIfPresent(String.self, forKey: .endDate)
        createdAt = try container.decode(String.self, forKey: .createdAt)
        updatedAt = try container.decode(String.self, forKey: .updatedAt)
        
        // 处理数字到布尔值的转换
        if let activeValue = try? container.decode(Int.self, forKey: .isActive) {
            isActive = activeValue != 0
        } else {
            isActive = try container.decode(Bool.self, forKey: .isActive)
        }
        
        if let editableValue = try? container.decode(Int.self, forKey: .isEditable) {
            isEditable = editableValue != 0
        } else {
            isEditable = try container.decode(Bool.self, forKey: .isEditable)
        }
    }
}

// MARK: - 内容类型
enum ContentType: String, Codable, CaseIterable {
    case text = "text"
    case html = "html"
    case mixed = "mixed"
    
    var displayName: String {
        switch self {
        case .text: return "纯文本"
        case .html: return "HTML"
        case .mixed: return "混合模式"
        }
    }
}

// MARK: - 公告类型
enum AnnouncementType: String, Codable, CaseIterable {
    case info = "info"
    case warning = "warning"
    case error = "error"
    case success = "success"
    
    var displayName: String {
        switch self {
        case .info: return "信息"
        case .warning: return "警告"
        case .error: return "错误"
        case .success: return "成功"
        }
    }
    
    var iconName: String {
        switch self {
        case .info: return "info.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.circle.fill"
        case .success: return "checkmark.circle.fill"
        }
    }
    
    var color: String {
        switch self {
        case .info: return "blue"
        case .warning: return "orange"
        case .error: return "red"
        case .success: return "green"
        }
    }
}

// MARK: - 显示模式
enum DisplayMode: String, Codable, CaseIterable {
    case once = "once"           // 只显示一次
    case everyTime = "every_time" // 每次打开都显示
    case interval = "interval"    // 按间隔显示
    
    var displayName: String {
        switch self {
        case .once: return "只显示一次"
        case .everyTime: return "每次打开都显示"
        case .interval: return "按间隔显示"
        }
    }
}

// MARK: - 公告响应模型
struct AnnouncementResponse: Codable {
    let success: Bool
    let message: String?
    let data: [Announcement]?
}

// MARK: - 公告显示记录
struct AnnouncementDisplayRecord: Codable {
    let announcementId: String
    var lastDisplayTime: Date
    var displayCount: Int
    
    enum CodingKeys: String, CodingKey {
        case announcementId = "announcement_id"
        case lastDisplayTime = "last_display_time"
        case displayCount = "display_count"
    }
}

// MARK: - 公告管理器
class AnnouncementManager: ObservableObject {
    static let shared = AnnouncementManager()
    
    @Published var announcements: [Announcement] = []
    @Published var shouldShowAnnouncement: Bool = false
    @Published var currentAnnouncement: Announcement?
    
    private let userDefaults = UserDefaults.standard
    private let displayRecordsKey = "Feather.announcement.displayRecords"
    
    private init() {}
    
    // MARK: - 获取公告
    func fetchAnnouncements() async {
        guard let url = APIConfig.getAnnouncementsURL() else {
            print("❌ [AnnouncementManager] Failed to get announcements URL")
            return
        }
        
        print("🔔 [AnnouncementManager] 开始获取公告，URL: \(url.absoluteString)")
        
        // 重置显示状态，确保重新检查公告
        await MainActor.run {
            shouldShowAnnouncement = false
            currentAnnouncement = nil
        }
        
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            
            // 打印原始响应数据用于调试
            if let responseString = String(data: data, encoding: .utf8) {
                print("🔔 [AnnouncementManager] 原始API响应: \(responseString)")
            }
            
            let response = try JSONDecoder().decode(AnnouncementResponse.self, from: data)
            
            print("🔔 [AnnouncementManager] API响应: success=\(response.success), data count=\(response.data?.count ?? 0)")
            
            if response.success, let announcements = response.data {
                let activeAnnouncements = announcements.filter { $0.isActive }
                print("🔔 [AnnouncementManager] 活跃公告数量: \(activeAnnouncements.count)")
                
                // 打印每个公告的详细信息
                for (index, announcement) in activeAnnouncements.enumerated() {
                    print("🔔 [AnnouncementManager] 公告\(index + 1): \(announcement.title)")
                    print("   - 类型: \(announcement.type.rawValue)")
                    print("   - 显示模式: \(announcement.displayMode.rawValue)")
                    print("   - 开始时间: \(announcement.startDate ?? "无")")
                    print("   - 结束时间: \(announcement.endDate ?? "无")")
                    print("   - 是否活跃: \(announcement.isActive)")
                }
                
                await MainActor.run {
                    self.announcements = activeAnnouncements
                    self.checkAndShowAnnouncement()
                }
            } else {
                print("❌ [AnnouncementManager] API返回失败: \(response.message ?? "未知错误")")
            }
        } catch {
            print("❌ [AnnouncementManager] Failed to fetch announcements: \(error.localizedDescription)")
            print("❌ [AnnouncementManager] 错误详情: \(error)")
            
            // 如果是解码错误，打印更多信息
            if let decodingError = error as? DecodingError {
                switch decodingError {
                case .typeMismatch(let type, let context):
                    print("❌ [AnnouncementManager] 类型不匹配: \(type), 路径: \(context.codingPath)")
                case .valueNotFound(let type, let context):
                    print("❌ [AnnouncementManager] 值未找到: \(type), 路径: \(context.codingPath)")
                case .keyNotFound(let key, let context):
                    print("❌ [AnnouncementManager] 键未找到: \(key), 路径: \(context.codingPath)")
                case .dataCorrupted(let context):
                    print("❌ [AnnouncementManager] 数据损坏: \(context.debugDescription)")
                @unknown default:
                    print("❌ [AnnouncementManager] 未知解码错误")
                }
            }
        }
    }
    
    // MARK: - 检查并显示公告
    func checkAndShowAnnouncement() {
        let now = Date()
        print("🔔 [AnnouncementManager] 开始检查公告，共 \(announcements.count) 条")
        
        // 按优先级排序（优先级高的在前）
        let sortedAnnouncements = announcements.sorted { $0.priority > $1.priority }
        
        for announcement in sortedAnnouncements {
            print("🔔 [AnnouncementManager] 检查公告: \(announcement.title), 优先级: \(announcement.priority)")
            
            // 检查时间范围
            if let startDate = announcement.startDate,
               let start = parseDate(startDate),
               now < start {
                print("🔔 [AnnouncementManager] 公告未到开始时间: \(announcement.title)")
                continue
            }
            
            if let endDate = announcement.endDate,
               let end = parseDate(endDate),
               now > end {
                print("🔔 [AnnouncementManager] 公告已过期: \(announcement.title)")
                continue
            }
            
            // 检查显示条件
            if shouldDisplayAnnouncement(announcement) {
                print("🔔 [AnnouncementManager] 显示公告: \(announcement.title)")
                currentAnnouncement = announcement
                shouldShowAnnouncement = true
                recordAnnouncementDisplay(announcement)
                break // 只显示优先级最高的公告
            } else {
                print("🔔 [AnnouncementManager] 公告不满足显示条件: \(announcement.title)")
            }
        }
        
        if !shouldShowAnnouncement {
            print("🔔 [AnnouncementManager] 没有可显示的公告")
        }
    }
    
    // MARK: - 解析日期
    private func parseDate(_ dateString: String) -> Date? {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        formatter.timeZone = TimeZone.current
        return formatter.date(from: dateString)
    }
    
    // MARK: - 判断是否应该显示公告
    private func shouldDisplayAnnouncement(_ announcement: Announcement) -> Bool {
        let records = getDisplayRecords()
        let record = records[announcement.id]
        
        print("🔔 [AnnouncementManager] 检查显示条件 - 公告: \(announcement.title)")
        print("   - 显示模式: \(announcement.displayMode.rawValue)")
        print("   - 是否有显示记录: \(record != nil)")
        
        switch announcement.displayMode {
        case .once:
            let shouldShow = record == nil
            print("   - 只显示一次模式，应该显示: \(shouldShow)")
            return shouldShow
            
        case .everyTime:
            print("   - 每次显示模式，应该显示: true")
            return true
            
        case .interval:
            guard let interval = announcement.displayInterval,
                  let lastDisplay = record?.lastDisplayTime else {
                print("   - 间隔显示模式，无间隔或记录，应该显示: true")
                return true
            }
            
            let hoursSinceLastDisplay = Date().timeIntervalSince(lastDisplay) / 3600
            let shouldShow = hoursSinceLastDisplay >= Double(interval)
            print("   - 间隔显示模式，间隔: \(interval)小时，距离上次显示: \(hoursSinceLastDisplay)小时，应该显示: \(shouldShow)")
            return shouldShow
        }
    }
    
    // MARK: - 记录公告显示
    private func recordAnnouncementDisplay(_ announcement: Announcement) {
        var records = getDisplayRecords()
        let now = Date()
        
        if var existingRecord = records[announcement.id] {
            existingRecord.lastDisplayTime = now
            existingRecord.displayCount += 1
            records[announcement.id] = existingRecord
        } else {
            records[announcement.id] = AnnouncementDisplayRecord(
                announcementId: announcement.id,
                lastDisplayTime: now,
                displayCount: 1
            )
        }
        
        saveDisplayRecords(records)
    }
    
    // MARK: - 关闭公告
    func dismissAnnouncement() {
        shouldShowAnnouncement = false
        currentAnnouncement = nil
    }
    
    // MARK: - 获取显示记录
    private func getDisplayRecords() -> [String: AnnouncementDisplayRecord] {
        guard let data = userDefaults.data(forKey: displayRecordsKey),
              let records = try? JSONDecoder().decode([String: AnnouncementDisplayRecord].self, from: data) else {
            return [:]
        }
        return records
    }
    
    // MARK: - 保存显示记录
    private func saveDisplayRecords(_ records: [String: AnnouncementDisplayRecord]) {
        if let data = try? JSONEncoder().encode(records) {
            userDefaults.set(data, forKey: displayRecordsKey)
        }
    }
    
    // MARK: - 清除显示记录
    func clearDisplayRecords() {
        userDefaults.removeObject(forKey: displayRecordsKey)
    }
}
