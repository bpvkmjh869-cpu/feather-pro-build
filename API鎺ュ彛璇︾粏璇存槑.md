# API接口详细说明文档

本文档详细说明Feather App中所有API接口的定义、使用方法及修改指南。

---

## 📍 API配置核心文件

**文件路径**: `Feather/Utilities/APIConfig.swift`

这是所有API接口的统一配置中心，所有API请求都基于此配置。

---

## 🌐 服务器基础配置

### 当前配置

```swift
// 开发环境
static let baseURL = "https://sgin.0210.net"

// 生产环境  
static let baseURL = "https://sgin.0210.net"

// API路径前缀
static let apiPrefix = "/api"
```

### 完整API URL构建规则

```
完整URL = baseURL + apiPrefix + 接口路径
示例: https://sgin.0210.net/api/public/recommended-sources
```

---

## 📋 API接口列表

### 1. 推荐软件源接口

**接口名称**: `recommendedSources`  
**完整路径**: `/api/public/recommended-sources`  
**完整URL**: `https://sgin.0210.net/api/public/recommended-sources`

**用途**: 获取推荐的软件源列表

**使用位置**:
- `Feather/Views/Sources/SourcesAddView.swift` (第301行)

**调用方法**:
```swift
guard let apiURL = APIConfig.getRecommendedSourcesURL() else {
    // 错误处理
    return
}
```

**修改示例**:
```swift
// 在 APIConfig.swift 第24行
static let recommendedSources = "\(baseURL)\(apiPrefix)/public/custom-recommended-sources"
```

---

### 2. 强制推荐软件源接口

**接口名称**: `forceRecommendedSources`  
**完整路径**: `/api/public/force-recommended-sources`  
**完整URL**: `https://sgin.0210.net/api/public/force-recommended-sources`

**用途**: 获取强制推荐的软件源（用户必须添加）

**使用位置**:
- `Feather/Views/Sources/SourcesAddView.swift` (第330行)
- `Feather/FeatherApp.swift` (第804行)

**调用方法**:
```swift
guard let apiURL = APIConfig.getForceRecommendedSourcesURL() else {
    // 错误处理
    return
}
```

---

### 3. 软件源黑名单检查接口

**接口名称**: `checkSource`  
**完整路径**: `/api/public/check-source`  
**完整URL**: `https://sgin.0210.net/api/public/check-source`

**用途**: 检查软件源是否在黑名单中

**使用位置**:
- `Feather/Views/Sources/SourcesAddView.swift` (第57行)

**调用方法**:
```swift
guard let apiURL = APIConfig.getCheckSourceURL() else {
    return false
}
```

**请求方式**: 通常为POST，需要传递软件源URL

---

### 4. UDID黑名单检查接口

**接口名称**: `checkUdid`  
**完整路径**: `/api/public/check-udid`  
**完整URL**: `https://sgin.0210.net/api/public/check-udid`

**用途**: 检查设备UDID是否在黑名单中

**使用位置**:
- `Feather/FeatherApp.swift` (第345行)

**调用方法**:
```swift
guard !udid.isEmpty, let url = APIConfig.getCheckUdidURL() else { 
    return 
}
```

**请求方式**: 通常需要传递UDID参数

---

### 5. 卡密兑换接口

**接口名称**: `redeemCode`  
**完整路径**: `/api/public/redeem-code`  
**完整URL**: `https://sgin.0210.net/api/public/redeem-code`

**用途**: 兑换卡密/解锁码

**调用方法**:
```swift
guard let url = APIConfig.getRedeemCodeURL() else {
    return
}
```

---

### 6. 公告接口

**接口名称**: `announcements`  
**完整路径**: `/api/public/announcements`  
**完整URL**: `https://sgin.0210.net/api/public/announcements`

**用途**: 获取应用公告列表

**使用位置**:
- `Feather/Models/Announcement.swift` (第203行)

**调用方法**:
```swift
guard let url = APIConfig.getAnnouncementsURL() else {
    return
}
```

---

### 7. 版本更新接口

**接口名称**: `versionUpdate`  
**完整路径**: `/api/public/version-update`  
**完整URL**: `https://sgin.0210.net/api/public/version-update`

**用途**: 检查应用版本更新

**使用位置**:
- `Feather/Models/VersionUpdate.swift` (第256行)

**调用方法**:
```swift
guard let url = APIConfig.getVersionUpdateURL() else {
    return
}
```

---

### 8. 版本更新设置接口

**接口名称**: `versionSettings`  
**完整路径**: `/api/public/version-settings`  
**完整URL**: `https://sgin.0210.net/api/public/version-settings`

**用途**: 获取版本更新相关设置

**使用位置**:
- `Feather/Models/VersionUpdate.swift` (第143行)

**调用方法**:
```swift
guard let url = APIConfig.getVersionSettingsURL() else {
    return
}
```

---

### 9. 云端证书接口

**接口名称**: `cloudCertificates`  
**完整路径**: `/api/public/cloud-certificates`  
**完整URL**: `https://sgin.0210.net/api/public/cloud-certificates`

**用途**: 获取云端证书列表

**使用位置**:
- `Feather/Models/CloudCertificate.swift` (第61行)

**调用方法**:
```swift
guard let url = APIConfig.getCloudCertificatesURL() else {
    return
}
```

**下载证书URL**:
```swift
// 下载指定ID的证书
guard let url = APIConfig.getCloudCertificateDownloadURL(id: certificateId) else {
    return nil
}
// 完整URL: https://sgin.0210.net/api/public/cloud-certificates/{id}/download
```

---

## 🔧 其他API接口（不在APIConfig中定义）

### 1. 社交链接接口

**文件**: `Feather/Services/SocialLinkService.swift`  
**完整路径**: `/api/public/system-social-links`  
**完整URL**: `https://sgin.0210.net/api/public/system-social-links`

**代码位置**: 第26行

```swift
guard let url = URL(string: "\(APIConfig.baseURL)\(APIConfig.apiPrefix)/public/system-social-links") else {
```

**修改方法**:
```swift
// 直接修改路径
guard let url = URL(string: "\(APIConfig.baseURL)\(APIConfig.apiPrefix)/public/social-links") else {
```

---

### 2. QQ群接口

**文件**: `Feather/Services/QQGroupService.swift`  
**完整路径**: `/api/public/qq-groups`  
**完整URL**: `https://sgin.0210.net/api/public/qq-groups`

**代码位置**: 第26行

```swift
guard let url = URL(string: "\(APIConfig.baseURL)\(APIConfig.apiPrefix)/public/qq-groups") else {
```

**修改方法**:
```swift
// 直接修改路径
guard let url = URL(string: "\(APIConfig.baseURL)\(APIConfig.apiPrefix)/public/groups") else {
```

---

## 🛠️ 如何添加新API接口

### 步骤1: 在APIConfig.swift中添加接口定义

```swift
// 在APIConfig结构体中添加
static let newFeatureAPI = "\(baseURL)\(apiPrefix)/public/new-feature"
```

### 步骤2: 添加URL获取方法

```swift
/// 获取新功能API URL
static func getNewFeatureAPIURL() -> URL? {
    return URL(string: newFeatureAPI)
}
```

### 步骤3: 在需要使用的地方调用

```swift
guard let url = APIConfig.getNewFeatureAPIURL() else {
    print("❌ 无法创建API URL")
    return
}

// 发送网络请求
URLSession.shared.dataTask(with: url) { data, response, error in
    // 处理响应
}.resume()
```

---

## 📝 修改API接口的完整示例

### 示例1: 修改服务器地址

**修改前**:
```swift
struct Production {
    static let baseURL = "https://sgin.0210.net"
}
```

**修改后**:
```swift
struct Production {
    static let baseURL = "https://api.mycompany.com"
}
```

**效果**: 所有API接口的URL都会自动更新

---

### 示例2: 修改API路径前缀

**修改前**:
```swift
static let apiPrefix = "/api"
```

**修改后**:
```swift
static let apiPrefix = "/v2/api"
```

**效果**: 所有接口路径变为 `/v2/api/public/...`

---

### 示例3: 修改特定接口路径

**修改前**:
```swift
static let recommendedSources = "\(baseURL)\(apiPrefix)/public/recommended-sources"
```

**修改后**:
```swift
static let recommendedSources = "\(baseURL)\(apiPrefix)/public/sources/recommended"
```

---

## 🔍 API请求调试

### 1. 查看请求URL

在代码中添加日志：

```swift
print("🔗 [API] 请求URL: \(url.absoluteString)")
```

### 2. 查看请求参数

```swift
if let request = request as? NSURLRequest {
    print("📤 [API] 请求参数: \(request)")
}
```

### 3. 查看响应数据

```swift
if let data = data {
    if let jsonString = String(data: data, encoding: .utf8) {
        print("📥 [API] 响应数据: \(jsonString)")
    }
}
```

---

## ✅ 修改检查清单

修改API接口后，请检查：

- [ ] 服务器地址是否正确
- [ ] API路径是否正确
- [ ] 所有使用该接口的地方都已更新
- [ ] 网络请求方式（GET/POST）是否正确
- [ ] 请求参数格式是否正确
- [ ] 响应数据格式是否匹配
- [ ] 错误处理是否完善

---

## 📚 相关文件列表

| 文件路径 | 说明 |
|---------|------|
| `Feather/Utilities/APIConfig.swift` | ⭐ API配置核心文件 |
| `Feather/Services/SocialLinkService.swift` | 社交链接服务 |
| `Feather/Services/QQGroupService.swift` | QQ群服务 |
| `Feather/Models/Announcement.swift` | 公告模型 |
| `Feather/Models/VersionUpdate.swift` | 版本更新模型 |
| `Feather/Models/CloudCertificate.swift` | 云端证书模型 |
| `Feather/Views/Sources/SourcesAddView.swift` | 软件源添加视图 |
| `Feather/FeatherApp.swift` | 应用入口 |

---

**文档版本**: 1.0  
**最后更新**: 2025-11-03

