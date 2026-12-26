import UIKit
import Foundation
import Zip

/// 临时应用信息结构体，用于图标解析和应用查找
struct TempAppInfo: AppInfoPresentable {
    let uuid: String?
    let icon: String?
    let appDirectory: URL
    let isSigned: Bool
    
    init(uuid: String?, icon: String?, appDirectory: URL, isSigned: Bool = false) {
        self.uuid = uuid
        self.icon = icon
        self.appDirectory = appDirectory
        self.isSigned = isSigned
    }
    
    var name: String? { nil }
    var identifier: String? { nil }
    var version: String? { nil }
    var source: URL? { nil }
    var date: Date? { nil }
}

/// 图标查找器
class IconFinder {
    
    // MARK: - Caches
    
    /// 快速图标缓存（用于同步查找）
    private static var quickIconCache: [String: UIImage] = [:]
    
    /// 预加载缓存（用于异步查找）
    private static var preloadCache: [String: UIImage] = [:]
    
    // MARK: - Public Methods
    
    /// 设置快速缓存
    static func setQuickCache(key: String, image: UIImage) {
        print("🔍 IconFinder: 设置缓存，键: \(key)，图片尺寸: \(image.size)")
        quickIconCache[key] = image
    }
    
    /// 查找应用图标的多种策略（超轻量版本，避免卡顿）
    static func findAppIcon(for app: AppInfoPresentable) -> UIImage? {
        guard let appDirectory = _getAppDirectory(for: app),
              let uuid = app.uuid else {
            return nil
        }
        
        let cacheKey = "\(uuid)_quick"
        
        // 检查快速缓存
        if let cachedIcon = quickIconCache[cacheKey] {
            print("🔍 IconFinder: 从缓存中找到图标，UUID: \(uuid)")
            return cachedIcon
        } else {
            print("🔍 IconFinder: 缓存中没有图标，UUID: \(uuid)，缓存键: \(cacheKey)")
        }
        
        // 策略1: 如果是Signed应用，尝试从Signed目录直接加载图标
        if appDirectory.path.contains("/Signed/") {
            if let image = loadIconFromSignedDirectory(appDirectory) {
                quickIconCache[cacheKey] = image
                return image
            }
        }
        
        // 策略2: 使用存储的图标文件名
        if let iconFileName = app.icon {
            if let image = loadIcon(from: appDirectory, fileName: iconFileName) {
                quickIconCache[cacheKey] = image
                return image
            }
        }
        
        // 策略3: 从Bundle获取图标文件名
        if let bundle = Bundle(url: appDirectory),
           let iconFileName = bundle.iconFileName {
            if let image = loadIcon(from: appDirectory, fileName: iconFileName) {
                quickIconCache[cacheKey] = image
                return image
            }
        }
        
        // 策略4: 尝试常见的图标名称（超小列表，避免卡顿）
        let commonNames = ["AppIcon", "Icon", "icon", "AppIcon@2x", "Icon@2x", "AppIcon60x60"]
        for name in commonNames {
            if let image = loadIcon(from: appDirectory, fileName: name) {
                quickIconCache[cacheKey] = image
                return image
            }
        }
        
        // 策略5: 尝试从Assets.car文件解析图标
        let assetsCarPath = appDirectory.appendingPathComponent("Assets.car")
        if FileManager.default.fileExists(atPath: assetsCarPath.path) {
            // 使用更简单的方法：直接尝试从Bundle加载图标
            if let bundle = Bundle(url: appDirectory) {
                // 首先尝试从Info.plist获取真实的图标名称
                var iconNames: [String] = []
                if let infoPlistPath = bundle.path(forResource: "Info", ofType: "plist"),
                   let infoPlist = NSDictionary(contentsOfFile: infoPlistPath) {
                    
                    // 获取CFBundleIcons中的图标名称
                    if let bundleIcons = infoPlist["CFBundleIcons"] as? [String: Any],
                       let primaryIcon = bundleIcons["CFBundlePrimaryIcon"] as? [String: Any],
                       let iconFiles = primaryIcon["CFBundleIconFiles"] as? [String] {
                        iconNames.append(contentsOf: iconFiles)
                    }
                    
                    // 获取CFBundleIconName
                    if let iconName = infoPlist["CFBundleIconName"] as? String {
                        iconNames.append(iconName)
                    }
                }
                
                // 添加常见的图标名称作为备选
                let commonNames = [
                    "AppIcon", "AppIcon60x60", "AppIcon@2x", "AppIcon@3x", 
                    "Icon", "icon", "icon@2x", "icon@3x",
                    // Flutter应用常见图标名称
                    "flutter_icon", "FlutterIcon", "flutter_logo", "FlutterLogo",
                    "app_icon", "App_Icon", "app_logo", "App_Logo",
                    "logo", "Logo", "LOGO", "LOGO@2x", "LOGO@3x",
                    "default_icon", "DefaultIcon", "default_logo", "DefaultLogo"
                ]
                iconNames.append(contentsOf: commonNames)
                
                // 去重
                iconNames = Array(Set(iconNames))
                
                for name in iconNames {
                    if let image = UIImage(named: name, in: bundle, compatibleWith: nil) {
                        quickIconCache[cacheKey] = image
                        return image
                    }
                }
            }
        }
        
        // 如果所有方法都失败，返回nil
        print("🔍 IconFinder: 所有策略都失败，返回nil")
        return nil
    }
    
    /// 异步查找应用图标（完整版本）
    static func findAppIconAsync(for app: AppInfoPresentable, completion: @escaping (UIImage?) -> Void) {
        guard let appDirectory = _getAppDirectory(for: app),
              let uuid = app.uuid else {
            completion(nil)
            return
        }
        
        let cacheKey = "\(uuid)_preload"
        
        // 检查预加载缓存
        if let cachedIcon = preloadCache[cacheKey] {
            completion(cachedIcon)
            return
        }
        
        DispatchQueue.global(qos: .userInitiated).async {
            // 使用完整的查找策略
            let icon = findAppIconComplete(for: app)
            if let icon = icon {
                preloadCache[cacheKey] = icon
            }
            DispatchQueue.main.async {
                completion(icon)
            }
        }
    }
    
    /// 完整的图标查找（用于导入时）
    public static func findAppIconComplete(for app: AppInfoPresentable) -> UIImage? {
        guard let appDirectory = _getAppDirectory(for: app) else { return nil }
        
        // 使用存储的图标文件名
        if let iconFileName = app.icon {
            if let image = loadIcon(from: appDirectory, fileName: iconFileName) {
                return image
            }
        }
        
        // 从Bundle获取图标文件名
        if let bundle = Bundle(url: appDirectory),
           let iconFileName = bundle.iconFileName {
            if let image = loadIcon(from: appDirectory, fileName: iconFileName) {
                return image
            }
        }
        
        // 尝试常见的图标名称
        let commonNames = [
            "AppIcon", "AppIcon60x60", "AppIcon@2x", "AppIcon@3x",
            "Icon", "Icon@2x", "Icon@3x",
            "icon", "icon@2x", "icon@3x",
            "flutter_icon", "FlutterIcon", "flutter_logo", "FlutterLogo",
            "app_icon", "App_Icon", "app_logo", "App_Logo",
            "logo", "Logo", "LOGO", "LOGO@2x", "LOGO@3x",
            "default_icon", "DefaultIcon", "default_logo", "DefaultLogo"
        ]
        
        for name in commonNames {
            if let image = loadIcon(from: appDirectory, fileName: name) {
                return image
            }
        }
        
        // 扫描PNG文件
        let fileManager = FileManager.default
        do {
            let contents = try fileManager.contentsOfDirectory(at: appDirectory, includingPropertiesForKeys: nil)
            var candidateImages: [(image: UIImage, score: Int)] = []
            
            for url in contents {
                if url.pathExtension.lowercased() == "png" {
                    let fileName = url.lastPathComponent
                    if let image = UIImage(contentsOfFile: url.path) {
                        let size = image.size
                        if size.width >= 29 && size.width <= 1024 && size.height >= 29 && size.height <= 1024 {
                            if !fileName.contains("Launch") && !fileName.contains("Splash") && !fileName.contains("Background") && !fileName.contains("Tab") {
                                let score = calculateIconScore(size: size, fileName: fileName)
                                candidateImages.append((image: image, score: score))
                            }
                        }
                    }
                }
            }
            
            candidateImages.sort { $0.score > $1.score }
            if let bestIcon = candidateImages.first {
                return bestIcon.image
            }
        } catch {
            // 忽略错误
        }
        
        // 尝试从Assets.car解析
        let assetsCarPath = appDirectory.appendingPathComponent("Assets.car")
        if FileManager.default.fileExists(atPath: assetsCarPath.path) {
            if let bundle = Bundle(url: appDirectory) {
                let iconNames = ["AppIcon", "Icon", "icon", "AppIcon@2x", "Icon@2x", "AppIcon60x60"]
                for name in iconNames {
                    if let image = UIImage(named: name, in: bundle, compatibleWith: nil) {
                        return image
                    }
                }
            }
        }
        
        return nil
    }
    
    // MARK: - Private Methods
    
    /// 获取应用目录的辅助方法
    private static func _getAppDirectory(for app: AppInfoPresentable) -> URL? {
        // 如果app是TempAppInfo，直接返回其appDirectory
        if let tempApp = app as? TempAppInfo {
            return tempApp.appDirectory
        }
        
        // 对于已签名应用，需要特殊处理
        if app.isSigned {
            // 已签名应用只有IPA文件，需要从IPA中提取图标
            return _getSignedAppDirectory(for: app)
        }
        
        // 否则使用Storage的方法
        return Storage.shared.getAppDirectory(for: app)
    }
    
    /// 获取已签名应用目录的辅助方法
    private static func _getSignedAppDirectory(for app: AppInfoPresentable) -> URL? {
        guard let uuid = app.uuid else { 
            print("🔍 IconFinder: UUID为空")
            return nil 
        }
        let uuidDirectory = FileManager.default.signed(uuid)
        print("🔍 IconFinder: 查找Signed目录中的图标文件: \(uuidDirectory.path)")
        
        // 首先尝试查找已复制的图标文件
        let commonIconNames = [
            "AppIcon.png", "AppIcon", "Icon.png", "Icon", 
            "icon.png", "icon", "AppIcon60x60.png", "AppIcon@2x.png",
            "icon@3x.png", "icon@2x.png", "FRIcon60x60@2x.png",
            // 添加更多常见的图标文件名
            "logo_youtube_2024_q4_color60x60.png", "logo_youtube_2024_q4_color60x60",
            "AppIcon@3x.png", "Icon@3x.png", "AppIcon76x76@2x~ipad.png",
            "FRIcon76x76@2x~ipad.png", "AppIcon76x76@2x.png"
        ]
        
        for iconName in commonIconNames {
            let iconPath = uuidDirectory.appendingPathComponent(iconName)
            if FileManager.default.fileExists(atPath: iconPath.path) {
                print("🔍 IconFinder: 找到图标文件: \(iconPath.path)")
                // 返回图标文件所在的目录（Signed目录）
                return uuidDirectory
            }
        }
        
        // 尝试查找 .app 目录中的图标
        if let contents = try? FileManager.default.contentsOfDirectory(at: uuidDirectory, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) {
            for url in contents {
                if url.pathExtension == "app" {
                    print("🔍 IconFinder: 找到 .app 目录: \(url.path)")
                    return url
                }
            }
        }
        
        print("🔍 IconFinder: 未找到图标文件，使用默认图标")
        
        // 不再尝试从IPA解压，避免页面卡顿
        // 如果签名时没有复制图标，显示默认图标即可
        return nil
    }
    
    /// 加载图标文件
    private static func loadIcon(from appDirectory: URL, fileName: String) -> UIImage? {
        // 尝试直接加载
        let iconPath = appDirectory.appendingPathComponent(fileName)
        if FileManager.default.fileExists(atPath: iconPath.path) {
            return UIImage(contentsOfFile: iconPath.path)
        }
        
        // 尝试添加.png扩展名
        let pngPath = iconPath.appendingPathExtension("png")
        if FileManager.default.fileExists(atPath: pngPath.path) {
            return UIImage(contentsOfFile: pngPath.path)
        }
        
        // 尝试从Bundle加载
        if let bundle = Bundle(url: appDirectory) {
            return UIImage(named: fileName, in: bundle, compatibleWith: nil)
        }
        
        return nil
    }
    
    /// 从Signed目录直接加载图标文件
    private static func loadIconFromSignedDirectory(_ directory: URL) -> UIImage? {
        let commonIconNames = [
            "AppIcon.png", "AppIcon", "Icon.png", "Icon", 
            "icon.png", "icon", "AppIcon60x60.png", "AppIcon@2x.png",
            "icon@3x.png", "icon@2x.png", "FRIcon60x60@2x.png",
            // 添加更多常见的图标文件名
            "logo_youtube_2024_q4_color60x60.png", "logo_youtube_2024_q4_color60x60",
            "AppIcon@3x.png", "Icon@3x.png", "AppIcon76x76@2x~ipad.png",
            "FRIcon76x76@2x~ipad.png", "AppIcon76x76@2x.png"
        ]
        
        for iconName in commonIconNames {
            let iconPath = directory.appendingPathComponent(iconName)
            if FileManager.default.fileExists(atPath: iconPath.path) {
                if let image = UIImage(contentsOfFile: iconPath.path) {
                    return image
                }
            }
        }
        
        return nil
    }
    
    /// 计算图标分数
    private static func calculateIconScore(size: CGSize, fileName: String) -> Int {
        var score = 0
        
        // 尺寸分数
        let width = size.width
        let height = size.height
        
        if width == height { // 方形图标
            score += 100
            if width >= 60 && width <= 120 { score += 50 } // 理想尺寸
        }
        
        // 文件名分数
        let lowerFileName = fileName.lowercased()
        if lowerFileName.contains("appicon") { score += 200 }
        else if lowerFileName.contains("icon") { score += 100 }
        else if lowerFileName.contains("logo") { score += 50 }
        
        if lowerFileName.contains("@2x") { score += 20 }
        if lowerFileName.contains("@3x") { score += 10 }
        
        return score
    }
    
    // MARK: - Cache Management
    
    /// 清除所有缓存
    static func clearAllCache() {
        print("🔍 IconFinder: 清除所有缓存")
        quickIconCache.removeAll()
        preloadCache.removeAll()
    }
    
    /// 清除快速缓存
    static func clearQuickCache() {
        print("🔍 IconFinder: 清除快速缓存")
        quickIconCache.removeAll()
    }
    
    /// 清除预加载缓存
    static func clearPreloadCache() {
        print("🔍 IconFinder: 清除预加载缓存")
        preloadCache.removeAll()
    }
    
}