//
//  AssetsCarParser.swift
//  Feather
//
//  Created by Assistant on 2025-01-27.
//

import Foundation
import UIKit

/// Assets.car文件解析器
/// 用于从编译后的资源包中提取应用图标
class AssetsCarParser {
    
    /// 缓存已解析的图标
    private static var iconCache: [String: UIImage] = [:]
    
    /// 缓存已解析的所有图片
    private static var allImagesCache: [String: [UIImage]] = [:]
    
    /// 从Assets.car文件中提取应用图标（快速版本）
    static func extractAppIcon(from assetsCarPath: URL) -> UIImage? {
        guard FileManager.default.fileExists(atPath: assetsCarPath.path) else {
            return nil
        }
        
        let cacheKey = assetsCarPath.path
        
        // 检查缓存
        if let cachedIcon = iconCache[cacheKey] {
            return cachedIcon
        }
        
        // 快速解析：只尝试最可能成功的方法
        if let icon = extractAppIconFast(from: assetsCarPath) {
            iconCache[cacheKey] = icon
            return icon
        }
        
        return nil
    }
    
    /// 快速提取应用图标（避免卡顿）
    private static func extractAppIconFast(from assetsCarPath: URL) -> UIImage? {
        do {
            let data = try Data(contentsOf: assetsCarPath)
            
            // 方法1: 尝试使用系统API
            if let icon = extractUsingSystemAPI(data: data) {
                return icon
            }
            
            // 方法2: 尝试PNG头查找
            if let icon = extractUsingPNGHeader(data: data) {
                return icon
            }
            
            // 方法3: 尝试二进制解析（快速版本）
            if let icon = extractUsingBinaryParsingFast(data: data) {
                return icon
            }
            
        } catch {
            print("❌ AssetsCarParser: 无法读取Assets.car文件: \(error)")
        }
        
        return nil
    }
    
    /// 快速二进制解析（限制搜索范围）
    private static func extractUsingBinaryParsingFast(data: Data) -> UIImage? {
        let pngHeader: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        let dataBytes = data.withUnsafeBytes { $0.bindMemory(to: UInt8.self) }
        
        var bestImage: UIImage?
        var bestScore = 0
        
        // 限制搜索范围，只搜索前1MB数据（通常图标在前面）
        let searchLimit = min(data.count, 1024 * 1024)
        var offset = 0
        
        while offset < searchLimit - pngHeader.count {
            if dataBytes[offset..<offset + pngHeader.count].elementsEqual(pngHeader) {
                if let image = extractPNGFromOffset(data: data, offset: offset) {
                    let score = calculateIconScore(size: image.size)
                    if score > bestScore {
                        bestScore = score
                        bestImage = image
                    }
                }
            }
            offset += 1
        }
        
        return bestImage
    }
    
    /// 完整提取应用图标（用于后台加载）
    static func extractAppIconComplete(from assetsCarPath: URL) -> UIImage? {
        guard FileManager.default.fileExists(atPath: assetsCarPath.path) else {
            return nil
        }
        
        let cacheKey = assetsCarPath.path
        
        // 检查缓存
        if let cachedIcon = iconCache[cacheKey] {
            return cachedIcon
        }
        
        do {
            let data = try Data(contentsOf: assetsCarPath)
            if let icon = parseAssetsCar(data: data) {
                // 缓存结果
                iconCache[cacheKey] = icon
                return icon
            }
        } catch {
            print("❌ AssetsCarParser: 无法读取Assets.car文件: \(error)")
        }
        
        return nil
    }
    
    /// 解析Assets.car数据
    private static func parseAssetsCar(data: Data) -> UIImage? {
        // Assets.car文件格式分析
        // 这是一个简化的解析器，实际格式更复杂
        
        // 方法1: 尝试使用系统API
        if let icon = extractUsingSystemAPI(data: data) {
            return icon
        }
        
        // 方法2: 尝试二进制解析
        if let icon = extractUsingBinaryParsing(data: data) {
            return icon
        }
        
        // 方法3: 尝试查找PNG头
        if let icon = extractUsingPNGHeader(data: data) {
            return icon
        }
        
        // 方法4: 尝试解析Assets.car的特定格式
        if let icon = extractUsingAssetsCarFormat(data: data) {
            return icon
        }
        
        return nil
    }
    
    /// 使用系统API提取图标
    private static func extractUsingSystemAPI(data: Data) -> UIImage? {
        // 将数据写入临时文件
        let tempURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("temp_assets_\(UUID().uuidString).car")
        
        do {
            try data.write(to: tempURL)
            
            // 尝试创建Bundle并加载图标
            if let bundle = Bundle(url: tempURL.deletingLastPathComponent()) {
                let iconNames = ["AppIcon", "AppIcon60x60", "AppIcon@2x", "AppIcon@3x"]
                for name in iconNames {
                    if let icon = UIImage(named: name, in: bundle, compatibleWith: nil) {
                        try? FileManager.default.removeItem(at: tempURL)
                        return icon
                    }
                }
            }
            
            try? FileManager.default.removeItem(at: tempURL)
        } catch {
            try? FileManager.default.removeItem(at: tempURL)
        }
        
        return nil
    }
    
    /// 使用二进制解析提取图标
    private static func extractUsingBinaryParsing(data: Data) -> UIImage? {
        // 查找PNG文件头
        let pngHeader: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        let dataBytes = data.withUnsafeBytes { $0.bindMemory(to: UInt8.self) }
        
        var bestImage: UIImage?
        var bestScore = 0
        
        var offset = 0
        while offset < data.count - pngHeader.count {
            // 查找PNG头
            if dataBytes[offset..<offset + pngHeader.count].elementsEqual(pngHeader) {
                // 找到PNG头，尝试提取图片
                if let image = extractPNGFromOffset(data: data, offset: offset) {
                    // 计算图标评分
                    let score = calculateIconScore(size: image.size)
                    if score > bestScore {
                        bestScore = score
                        bestImage = image
                    }
                }
            }
            offset += 1
        }
        
        return bestImage
    }
    
    /// 使用PNG头查找提取图标
    private static func extractUsingPNGHeader(data: Data) -> UIImage? {
        let pngHeader: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        let dataBytes = data.withUnsafeBytes { $0.bindMemory(to: UInt8.self) }
        
        var bestImage: UIImage?
        var bestScore = 0
        
        var offset = 0
        while offset < data.count - pngHeader.count {
            if dataBytes[offset..<offset + pngHeader.count].elementsEqual(pngHeader) {
                if let image = extractPNGFromOffset(data: data, offset: offset) {
                    let size = image.size
                    let score = calculateIconScore(size: size)
                    
                    if score > bestScore {
                        bestScore = score
                        bestImage = image
                    }
                }
            }
            offset += 1
        }
        
        return bestImage
    }
    
    /// 从指定偏移量提取PNG图片
    private static func extractPNGFromOffset(data: Data, offset: Int) -> UIImage? {
        // 找到PNG结束标记
        let pngEnd: [UInt8] = [0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82]
        let dataBytes = data.withUnsafeBytes { $0.bindMemory(to: UInt8.self) }
        
        var endOffset = offset + 8 // 跳过PNG头
        while endOffset < data.count - pngEnd.count {
            if dataBytes[endOffset..<endOffset + pngEnd.count].elementsEqual(pngEnd) {
                endOffset += pngEnd.count
                break
            }
            endOffset += 1
        }
        
        // 提取PNG数据
        let pngData = data.subdata(in: offset..<endOffset)
        
        // 创建图片
        return UIImage(data: pngData)
    }
    
    /// 计算图标评分（尺寸越接近应用图标尺寸，评分越高）
    private static func calculateIconScore(size: CGSize) -> Int {
        let width = Int(size.width)
        let height = Int(size.height)
        
        // 应用图标常见尺寸
        let commonSizes = [
            (60, 60, 100),    // 1x
            (120, 120, 90),   // 2x
            (180, 180, 80),   // 3x
            (76, 76, 70),     // iPad 1x
            (152, 152, 60),   // iPad 2x
            (167, 167, 50),   // iPad Pro
            (1024, 1024, 40), // App Store
        ]
        
        for (w, h, score) in commonSizes {
            if width == w && height == h {
                return score
            }
        }
        
        // 如果尺寸接近，给部分分数
        for (w, h, baseScore) in commonSizes {
            if abs(width - w) <= 10 && abs(height - h) <= 10 {
                return baseScore - abs(width - w) - abs(height - h)
            }
        }
        
        // 如果尺寸合理，给基础分数
        if width >= 60 && height >= 60 && width <= 1024 && height <= 1024 {
            return 10
        }
        
        return 0
    }
    
    /// 使用Assets.car特定格式解析
    private static func extractUsingAssetsCarFormat(data: Data) -> UIImage? {
        // Assets.car文件通常包含多个图片资源
        // 我们需要找到最适合作为应用图标的图片
        
        let dataBytes = data.withUnsafeBytes { $0.bindMemory(to: UInt8.self) }
        
        // 查找可能的图片数据块
        var offset = 0
        var bestImage: UIImage?
        var bestScore = 0
        
        while offset < data.count - 100 {
            // 查找PNG头
            let pngHeader: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
            if dataBytes[offset..<offset + pngHeader.count].elementsEqual(pngHeader) {
                // 尝试提取PNG
                if let image = extractPNGFromOffset(data: data, offset: offset) {
                    let score = calculateIconScore(size: image.size)
                    if score > bestScore {
                        bestScore = score
                        bestImage = image
                    }
                }
            }
            
            // 查找JPEG头
            let jpegHeader: [UInt8] = [0xFF, 0xD8, 0xFF]
            if dataBytes[offset..<offset + jpegHeader.count].elementsEqual(jpegHeader) {
                // 尝试提取JPEG
                if let image = extractJPEGFromOffset(data: data, offset: offset) {
                    let score = calculateIconScore(size: image.size)
                    if score > bestScore {
                        bestScore = score
                        bestImage = image
                    }
                }
            }
            
            offset += 1
        }
        
        return bestImage
    }
    
    /// 从指定偏移量提取JPEG图片
    private static func extractJPEGFromOffset(data: Data, offset: Int) -> UIImage? {
        // 查找JPEG结束标记
        let jpegEnd: [UInt8] = [0xFF, 0xD9]
        let dataBytes = data.withUnsafeBytes { $0.bindMemory(to: UInt8.self) }
        
        var endOffset = offset + 3 // 跳过JPEG头
        while endOffset < data.count - jpegEnd.count {
            if dataBytes[endOffset..<endOffset + jpegEnd.count].elementsEqual(jpegEnd) {
                endOffset += jpegEnd.count
                break
            }
            endOffset += 1
        }
        
        // 提取JPEG数据
        let jpegData = data.subdata(in: offset..<endOffset)
        
        // 创建图片
        return UIImage(data: jpegData)
    }
}

// MARK: - 扩展方法
extension AssetsCarParser {
    
    /// 获取Assets.car中的所有图片
    static func getAllImages(from assetsCarPath: URL) -> [UIImage] {
        guard FileManager.default.fileExists(atPath: assetsCarPath.path) else {
            return []
        }
        
        let cacheKey = assetsCarPath.path
        
        // 检查缓存
        if let cachedImages = allImagesCache[cacheKey] {
            return cachedImages
        }
        
        do {
            let data = try Data(contentsOf: assetsCarPath)
            let images = extractAllImages(from: data)
            // 缓存结果
            allImagesCache[cacheKey] = images
            return images
        } catch {
            return []
        }
    }
    
    /// 从数据中提取所有图片
    private static func extractAllImages(from data: Data) -> [UIImage] {
        var images: [UIImage] = []
        let pngHeader: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
        let dataBytes = data.withUnsafeBytes { $0.bindMemory(to: UInt8.self) }
        
        var offset = 0
        while offset < data.count - pngHeader.count {
            if dataBytes[offset..<offset + pngHeader.count].elementsEqual(pngHeader) {
                if let image = extractPNGFromOffset(data: data, offset: offset) {
                    images.append(image)
                }
            }
            offset += 1
        }
        
        return images
    }
    
    /// 清理缓存
    static func clearCache() {
        iconCache.removeAll()
        allImagesCache.removeAll()
    }
    
    /// 清理特定文件的缓存
    static func clearCache(for assetsCarPath: URL) {
        let cacheKey = assetsCarPath.path
        iconCache.removeValue(forKey: cacheKey)
        allImagesCache.removeValue(forKey: cacheKey)
    }
}
