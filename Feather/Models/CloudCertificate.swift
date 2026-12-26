import Foundation
import Zip

// MARK: - 云端证书数据模型
struct CloudCertificate: Codable, Identifiable {
    let id: Int
    let certificateName: String
    let expirationDate: String?
    let isActive: Bool
    let createdAt: String
    let updatedAt: String?
    
    enum CodingKeys: String, CodingKey {
        case id
        case certificateName = "certificate_name"
        case expirationDate = "expiration_date"
        case isActive = "is_active"
        case createdAt = "created_at"
        case updatedAt = "updated_at"
    }
    
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        
        id = try container.decode(Int.self, forKey: .id)
        certificateName = try container.decode(String.self, forKey: .certificateName)
        expirationDate = try container.decodeIfPresent(String.self, forKey: .expirationDate)
        createdAt = try container.decode(String.self, forKey: .createdAt)
        updatedAt = try container.decodeIfPresent(String.self, forKey: .updatedAt)
        
        // 处理 isActive 字段的数字到布尔值转换
        let isActiveValue = try container.decode(Int.self, forKey: .isActive)
        isActive = isActiveValue == 1
    }
}

// MARK: - 云端证书API响应模型
struct CloudCertificateResponse: Codable {
    let success: Bool
    let message: String?
    let data: [CloudCertificate]
}

// MARK: - 云端证书管理器
class CloudCertificateManager: ObservableObject {
    static let shared = CloudCertificateManager()
    
    @Published var certificates: [CloudCertificate] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    
    private init() {}
    
    // MARK: - 获取云端证书列表
    func fetchCloudCertificates(udid: String) async {
        await MainActor.run {
            isLoading = true
            errorMessage = nil
        }
        
        guard let url = APIConfig.getCloudCertificatesURL() else {
            await MainActor.run {
                errorMessage = "无法创建云端证书API URL"
                isLoading = false
            }
            return
        }
        
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        
        // 添加UDID查询参数
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "udid", value: udid)]
        
        guard let finalURL = components?.url else {
            await MainActor.run {
                errorMessage = "无法构建请求URL"
                isLoading = false
            }
            return
        }
        
        request.url = finalURL
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            
            print("📦 [CloudCertificate] HTTP状态码: \(httpResponse.statusCode)")
            
            if httpResponse.statusCode == 200 {
                let responseString = String(data: data, encoding: .utf8) ?? ""
                print("📦 [CloudCertificate] 原始API响应: \(responseString)")
                
                do {
                    let apiResponse = try JSONDecoder().decode(CloudCertificateResponse.self, from: data)
                    
                    await MainActor.run {
                        if apiResponse.success {
                            certificates = apiResponse.data
                            print("✅ [CloudCertificate] 成功获取 \(apiResponse.data.count) 个云端证书")
                        } else {
                            errorMessage = apiResponse.message ?? "获取云端证书失败"
                            print("❌ [CloudCertificate] API返回错误: \(errorMessage ?? "未知错误")")
                        }
                        isLoading = false
                    }
                } catch {
                    print("❌ [CloudCertificate] JSON解析失败: \(error)")
                    print("📦 [CloudCertificate] 原始数据: \(responseString)")
                    await MainActor.run {
                        errorMessage = "数据解析失败: \(error.localizedDescription)"
                        isLoading = false
                    }
                }
            } else {
                let errorText = String(data: data, encoding: .utf8) ?? "未知错误"
                await MainActor.run {
                    errorMessage = "服务器错误: \(httpResponse.statusCode) - \(errorText)"
                    isLoading = false
                }
                print("❌ [CloudCertificate] 服务器错误: \(httpResponse.statusCode) - \(errorText)")
            }
        } catch {
            await MainActor.run {
                errorMessage = "网络请求失败: \(error.localizedDescription)"
                isLoading = false
            }
            print("❌ [CloudCertificate] 网络请求失败: \(error.localizedDescription)")
        }
    }
    
    // MARK: - 下载云端证书
    func downloadCloudCertificate(id: Int, udid: String) async -> (p12URL: URL, provisionURL: URL)? {
        guard let url = APIConfig.getCloudCertificateDownloadURL(id: id) else {
            print("❌ [CloudCertificate] 无法创建下载URL")
            return nil
        }
        
        var components = URLComponents(url: url, resolvingAgainstBaseURL: false)
        components?.queryItems = [URLQueryItem(name: "udid", value: udid)]
        
        guard let finalURL = components?.url else {
            print("❌ [CloudCertificate] 无法构建下载URL")
            return nil
        }
        
        var request = URLRequest(url: finalURL)
        request.httpMethod = "GET"
        
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            
            guard let httpResponse = response as? HTTPURLResponse else {
                throw URLError(.badServerResponse)
            }
            
            if httpResponse.statusCode == 200 {
                // 保存到临时文件
                let tempDir = FileManager.default.temporaryDirectory
                let fileName = "cloud_cert_\(id).zip"
                let zipURL = tempDir.appendingPathComponent(fileName)
                
                try data.write(to: zipURL)
                print("✅ [CloudCertificate] 证书下载成功: \(zipURL.path)")
                
                // 解压文件
                return await extractCertificateFiles(from: zipURL, id: id)
            } else {
                let errorText = String(data: data, encoding: .utf8) ?? "未知错误"
                print("❌ [CloudCertificate] 下载失败: \(httpResponse.statusCode) - \(errorText)")
                return nil
            }
        } catch {
            print("❌ [CloudCertificate] 下载失败: \(error.localizedDescription)")
            return nil
        }
    }
    
    // MARK: - 解压证书文件
    private func extractCertificateFiles(from zipURL: URL, id: Int) async -> (p12URL: URL, provisionURL: URL)? {
        let tempDir = FileManager.default.temporaryDirectory
        let extractDir = tempDir.appendingPathComponent("cloud_cert_\(id)_extracted")
        
        do {
            // 创建解压目录
            try FileManager.default.createDirectory(at: extractDir, withIntermediateDirectories: true)
            
            // 使用Zip库解压ZIP文件
            try Zip.unzipFile(zipURL, destination: extractDir, overwrite: true, password: nil)
            
            // 查找解压后的文件
            let contents = try FileManager.default.contentsOfDirectory(at: extractDir, includingPropertiesForKeys: nil)
            
            var p12URL: URL?
            var provisionURL: URL?
            
            for fileURL in contents {
                let fileExtension = fileURL.pathExtension.lowercased()
                if fileExtension == "p12" {
                    p12URL = fileURL
                } else if fileExtension == "mobileprovision" {
                    provisionURL = fileURL
                }
            }
            
            if let p12 = p12URL, let provision = provisionURL {
                print("✅ [CloudCertificate] 证书文件解压成功: P12=\(p12.path), Provision=\(provision.path)")
                
                // 延迟清理临时文件（给导入过程一些时间）
                DispatchQueue.global().asyncAfter(deadline: .now() + 5.0) {
                    self.cleanupTempFiles(zipURL: zipURL, extractDir: extractDir)
                }
                
                return (p12URL: p12, provisionURL: provision)
            } else {
                print("❌ [CloudCertificate] 解压后未找到证书文件")
                // 清理临时文件
                cleanupTempFiles(zipURL: zipURL, extractDir: extractDir)
                return nil
            }
        } catch {
            print("❌ [CloudCertificate] 解压证书文件失败: \(error.localizedDescription)")
            return nil
        }
    }
    
    // MARK: - 清理临时文件
    private func cleanupTempFiles(zipURL: URL, extractDir: URL) {
        do {
            // 删除ZIP文件
            if FileManager.default.fileExists(atPath: zipURL.path) {
                try FileManager.default.removeItem(at: zipURL)
                print("🧹 [CloudCertificate] 已清理ZIP文件: \(zipURL.path)")
            }
            
            // 删除解压目录
            if FileManager.default.fileExists(atPath: extractDir.path) {
                try FileManager.default.removeItem(at: extractDir)
                print("🧹 [CloudCertificate] 已清理解压目录: \(extractDir.path)")
            }
        } catch {
            print("⚠️ [CloudCertificate] 清理临时文件失败: \(error.localizedDescription)")
        }
    }
}
