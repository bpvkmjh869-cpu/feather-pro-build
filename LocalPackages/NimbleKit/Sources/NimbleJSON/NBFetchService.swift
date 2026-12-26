//
//  FetchService.swift
//  Loader
//
//  Created by samara on 14.03.2025.
//

import Foundation
import AltSourceKit

// MARK: - Class
public class NBFetchService {
	
	public enum NBFetchServiceError: Error, LocalizedError {
		case invalidURL
		case networkError(Error)
		case noData
		case parsingError(Error)
		
		public var errorDescription: String? {
			switch self {
			case .invalidURL: "The URL is invalid."
			case .networkError(let error): "Network error: \(error.localizedDescription)"
			case .noData: "No data received."
			case .parsingError(let error): "Failed to parse data: \(error.localizedDescription)"
			}
		}
	}
	
	public init() {}
}

// MARK: - Class extension: fetch
extension NBFetchService {
	public func fetch<T: Decodable>(
		from urlString: String,
		completion: @escaping (Result<T, Error>) -> Void
	) {
		guard let url = URL(string: urlString) else {
			completion(.failure(NBFetchServiceError.invalidURL))
			return
		}
		
		fetch(from: url, completion: completion)
	}
	
	public func fetch<T: Decodable>(
		from url: URL,
		completion: @escaping (Result<T, Error>) -> Void
	) {
		DispatchQueue.global(qos: .userInitiated).async {
			let task = URLSession.shared.dataTask(with: url) { data, response, error in
				if let error = error {
					completion(.failure(NBFetchServiceError.networkError(error)))
					return
				}
				
				guard let data = data else {
					completion(.failure(NBFetchServiceError.noData))
					return
				}
				
				do {
					// 尝试标准解码
					let decoder = JSONDecoder()
					let decodedData = try decoder.decode(T.self, from: data)
					// 对于 ASRepository，如果解析成功但 apps 为空，尝试加密源回退解码
					if T.self == ASRepository.self {
						if let repo = decodedData as? ASRepository, repo.apps.isEmpty {
							if let improved = self._decodeRepositoryWithFallbacks(from: data), !improved.apps.isEmpty {
								completion(.success(improved as! T))
								return
							}
						}
					}
					completion(.success(decodedData))
				} catch {
					// 添加详细的调试信息
					print("🔍 NBFetchService: 标准解码失败，URL: \(url)")
					print("🔍 NBFetchService: 错误信息: \(error)")
					
					// 打印原始数据用于调试
					if let jsonString = String(data: data, encoding: .utf8) {
						print("🔍 NBFetchService: 原始JSON数据: \(jsonString)")
					}
					
					// 如果标准解码失败，尝试处理加密或非常规格式（与后端 PHP 逻辑对齐）
					if T.self == ASRepository.self {
						if let repo = self._decodeRepositoryWithFallbacks(from: data) {
							completion(.success(repo as! T))
							return
						}
					}
					completion(.failure(NBFetchServiceError.parsingError(error)))
				}
			}
			
			task.resume()
		}
	}
}

private extension NBFetchService {
    func _tryParseJsonObject(from string: String) -> Any? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        // 直接 JSON
        if let jsonData = trimmed.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: jsonData) {
            return obj
        }
        // 提取 JSON 片段
        if let range = trimmed.range(of: "\\{[\\s\\S]*\\}|(\\[[\\s\\S]*\\])", options: .regularExpression) {
            let substr = String(trimmed[range])
            if let d = substr.data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) {
                return o
            }
        }
        // Base64 -> JSON
        if let decoded = Data(base64Encoded: trimmed, options: [.ignoreUnknownCharacters]),
           let obj = try? JSONSerialization.jsonObject(with: decoded) {
            return obj
        }
        return nil
    }
    
    func _tryDecodeViaOfficialApi(_ blob: String, timeout: TimeInterval = 10) -> Any? {
        // 使用独立的 URLSession 与委托队列，避免在 URLSession.shared 的回调队列内同步等待导致的潜在死锁
        let session: URLSession = {
            let cfg = URLSessionConfiguration.ephemeral
            cfg.timeoutIntervalForRequest = timeout
            cfg.timeoutIntervalForResource = timeout
            let queue = OperationQueue()
            queue.maxConcurrentOperationCount = 2
            queue.underlyingQueue = DispatchQueue(label: "NBFetchService.OfficialApi")
            return URLSession(configuration: cfg, delegate: nil, delegateQueue: queue)
        }()
        func decodeResponse(_ data: Data, label: String) -> Any? {
            let preview = String(data: data.prefix(1000), encoding: .utf8) ?? "<非UTF8数据>"
            print("🔍 NBFetchService: \(label) 返回前1000字节: \n\(preview)")
            if let obj = try? JSONSerialization.jsonObject(with: data) {
                if let arr = obj as? [Any] { print("🔍 NBFetchService: \(label) 解析为数组，数量=\(arr.count)") }
                else if let dict = obj as? [String: Any] { print("🔍 NBFetchService: \(label) 解析为字典，键=\(Array(dict.keys))") }
                return obj
            }
            if let b64 = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
               let decoded = Data(base64Encoded: b64, options: [.ignoreUnknownCharacters]) {
                print("🔍 NBFetchService: \(label) 返回Base64，尝试二次JSON解析，长度=\(decoded.count)")
                if let decodedString = String(data: decoded, encoding: .utf8) {
                    print("🔍 NBFetchService: \(label) 明文(完整):\n\(decodedString)")
                }
                if let obj = try? JSONSerialization.jsonObject(with: decoded) {
                    if let arr = obj as? [Any] { print("🔍 NBFetchService: \(label) (Base64)解析为数组，数量=\(arr.count)") }
                    else if let dict = obj as? [String: Any] { print("🔍 NBFetchService: \(label) (Base64)解析为字典，键=\(Array(dict.keys))") }
                    return obj
                }
            }
            return nil
        }
        
        func requestFormPOST(_ urlString: String) -> Any? {
            guard let apiURL = URL(string: urlString) else { return nil }
            var request = URLRequest(url: apiURL)
            request.httpMethod = "POST"
            request.timeoutInterval = timeout
            let encodedContent = blob.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
            let body = "content=" + encodedContent
            request.httpBody = body.data(using: .utf8)
            request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            request.setValue("NSKSign/1 CFNetwork/1240.0.4 Darwin/20.5.0", forHTTPHeaderField: "User-Agent")
            request.setValue("*/*", forHTTPHeaderField: "Accept")
            request.setValue("gzip, deflate", forHTTPHeaderField: "Accept-Encoding")
            request.setValue("keep-alive", forHTTPHeaderField: "Connection")
            request.setValue("", forHTTPHeaderField: "Expect")
            print("🔍 NBFetchService: 官方API Form POST(\(urlString))，length=\(blob.count)，timeout=\(Int(timeout))s")
            let semaphore = DispatchSemaphore(value: 0)
            var result: Any?
            var completed = false
            session.dataTask(with: request) { data, response, error in
                completed = true
                defer { semaphore.signal() }
                if let error { print("❌ NBFetchService: 官方API Form POST 失败: \(error.localizedDescription)"); return }
                guard let resp = response as? HTTPURLResponse else { print("❌ NBFetchService: 官方API Form POST 无响应"); return }
                print("🔍 NBFetchService: 官方API Form POST 状态码=\(resp.statusCode)")
                guard let data else { return }
                result = decodeResponse(data, label: "官方API Form POST")
            }.resume()
            if semaphore.wait(timeout: .now() + timeout) == .timedOut { if !completed { print("❌ NBFetchService: 官方API Form POST 超时(\(urlString))") } }
            return result
        }
        
        // 收敛到两个快速尝试：HTTPS Form POST -> HTTP Form POST
        
        // 先尝试 encrypt.php（部分源使用 appstore_v2）
        if let r = requestFormPOST("https://api.nuosike.com/encrypt.php") { return r }
        if let r = requestFormPOST("http://api.nuosike.com/encrypt.php") { return r }
        // 再尝试 api.php（旧接口）
        if let r = requestFormPOST("https://api.nuosike.com/api.php") { return r }
        if let r = requestFormPOST("http://api.nuosike.com/api.php") { return r }
        return nil
    }
    
    func _decodeRepositoryWithFallbacks(from data: Data) -> ASRepository? {
        // 1) 直接 JSON -> ASRepository（若 apps 非空直接返回，否则继续尝试回退）
        if let repo = try? JSONDecoder().decode(ASRepository.self, from: data) {
            if !repo.apps.isEmpty { return repo }
            print("🔍 NBFetchService: 标准解码得到空 apps，继续回退解码…")
        }
        
        // 2) 将 data 当作字符串再宽松解析
        if let text = String(data: data, encoding: .utf8) {
            // 2.1 直接/片段/Base64 -> 顶层对象
            if let top = _tryParseJsonObject(from: text) {
                if let repo = _decodeRepository(fromAny: top) { return repo }
                // 2.3 特殊: { "appstore": "..." }
                if let dict = top as? [String: Any], let enc = dict["appstore"] as? String {
                    // a) 先本地解析内部（作为候选）
                    var candidateRepo: ASRepository?
                    if let inner = _tryParseJsonObject(from: enc) {
                        candidateRepo = _decodeRepository(fromAny: inner)
                        if let c = candidateRepo, !c.apps.isEmpty { return c }
                    }
                    // b) 再通过官方 API 解码（优先选择 apps 非空的结果）
                    if let via = _tryDecodeViaOfficialApi(enc) {
                        print("🔍 NBFetchService: 官方API返回: \(via)")
                        if let payload = _extractPayloadFromResponse(via),
                           let repo = _decodeRepository(fromAny: payload), !repo.apps.isEmpty {
                            return repo
                        }
                        if let repo = _decodeRepository(fromAny: via), !repo.apps.isEmpty {
                            return repo
                        }
                    }
                    // c) 若 API 也未得到非空 apps，退回候选
                    if let c = candidateRepo { return c }
                }
            }
            // 3) 仅当文本看起来像加密负载时，才整体调用官方 API
            let looksLikeEncrypted: Bool = {
                if text.contains("\"appstore\"") { return true }
                let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                // 粗略 Base64 形态判断
                let base64Charset = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=\n\r\t ")
                let isAscii = trimmed.unicodeScalars.allSatisfy { base64Charset.contains($0) }
                return isAscii && trimmed.count > 64
            }()
            if looksLikeEncrypted, let via = _tryDecodeViaOfficialApi(text) {
                print("🔍 NBFetchService: 官方API返回(整体): \(via)")
                if let payload = _extractPayloadFromResponse(via) {
                    if let repo = _decodeRepository(fromAny: payload) { return repo }
                }
                if let repo = _decodeRepository(fromAny: via) { return repo }
            }
        }
        
        return nil
    }
    
    // 在多种返回结构中提取真正的仓库/应用负载
    func _extractPayloadFromResponse(_ any: Any) -> Any? {
        // 递归查找器：在任意层级寻找 [[String:Any]]
        func findNestedArrayOfDicts(_ node: Any) -> [[String: Any]]? {
            if let arr = node as? [[String: Any]] { return arr }
            if let arrAny = node as? [Any] {
                // 如果是任意数组，尝试判断是否为字典数组
                let dicts = arrAny.compactMap { $0 as? [String: Any] }
                if !dicts.isEmpty { return dicts }
                // 继续向下（通常没有必要，但以防万一）
                for e in arrAny {
                    if let r = findNestedArrayOfDicts(e) { return r }
                }
            }
            if let dict = node as? [String: Any] {
                for v in dict.values {
                    if let r = findNestedArrayOfDicts(v) { return r }
                    if let s = v as? String, let inner = _tryParseJsonObject(from: s) {
                        if let r = findNestedArrayOfDicts(inner) { return r }
                    }
                }
            }
            return nil
        }
        // 直接是数组或包含 apps 的字典
        if any is [Any] { return any }
        if let dict = any as? [String: Any] {
            // 常见字段优先
            let directKeys = ["apps", "data", "list", "items", "result", "res", "payload", "rows", "applications"]
            for k in directKeys {
                if let v = dict[k] {
                    // 若是字符串，可能是二次 Base64/JSON
                    if let s = v as? String, let inner = _tryParseJsonObject(from: s) { return inner }
                    return v
                }
            }
            // 二层嵌套（如 { code:1, data: { apps:[...] } }）
            if let data = dict["data"] as? [String: Any] {
                for k in directKeys {
                    if let v = data[k] { return v }
                }
                // data 若是字符串，尝试解析
                if let s = dict["data"] as? String, let inner = _tryParseJsonObject(from: s) { return inner }
            }
            if let result = dict["result"] as? [String: Any] {
                for k in directKeys {
                    if let v = result[k] { return v }
                }
            }
            // 如果还是不行，看看是否再次出现 "appstore" 字段（有些接口会二次封装）
            if let appstore = dict["appstore"] as? String {
                if let inner = _tryParseJsonObject(from: appstore) { return inner }
            }
            // 广泛扫描：寻找任意值为数组[[String:Any]]，且映射后有 app 的字段
            if let nested = findNestedArrayOfDicts(dict) {
                let mapped = _mapGenericAppsToAltstoreApps(nested)
                if !mapped.isEmpty { return ["apps": mapped] }
            }
        }
        return nil
    }
    
    func _decodeRepository(fromAny obj: Any) -> ASRepository? {
        // 递归查找器：在任意层级寻找 [[String: Any]]
        func findNestedArrayOfDicts(_ node: Any) -> [[String: Any]]? {
            if let arr = node as? [[String: Any]] { return arr }
            if let arrAny = node as? [Any] {
                let dicts = arrAny.compactMap { $0 as? [String: Any] }
                if !dicts.isEmpty { return dicts }
                for e in arrAny { if let r = findNestedArrayOfDicts(e) { return r } }
            }
            if let dict = node as? [String: Any] {
                for v in dict.values {
                    if let r = findNestedArrayOfDicts(v) { return r }
                    if let s = v as? String, let inner = _tryParseJsonObject(from: s) {
                        if let r = findNestedArrayOfDicts(inner) { return r }
                    }
                }
            }
            return nil
        }
        // 如果是数组（大概率是应用数组），包装为 {"apps": array}
        if let arr = obj as? [Any] {
            // 尝试直接包装
            if let d = try? JSONSerialization.data(withJSONObject: ["apps": arr]),
               let repo = try? JSONDecoder().decode(ASRepository.self, from: d),
               !repo.apps.isEmpty {
                return repo
            }
            // 尝试重映射到 AltStore 兼容字段后再包装
            if let raw = arr as? [[String: Any]] {
                let mapped = _mapGenericAppsToAltstoreApps(raw)
                if !mapped.isEmpty,
                   let d = try? JSONSerialization.data(withJSONObject: ["apps": mapped]),
                   let repo = try? JSONDecoder().decode(ASRepository.self, from: d) {
                    return repo
                }
            }
            return nil
        }
        // 如果是字典
        if let dict = obj as? [String: Any] {
            // 如果包含 apps 字段，直接尝试
            if let d = try? JSONSerialization.data(withJSONObject: dict),
               let repo = try? JSONDecoder().decode(ASRepository.self, from: d),
               !repo.apps.isEmpty {
                return repo
            }
            // 若不含 apps，但存在可能是应用数组的字段，尝试识别并包装（拆分以降低类型检查复杂度）
            let candidateKeys = ["apps", "data", "list", "items", "result", "res", "payload", "rows", "applications"]
            var anyApps: [Any]? = nil
            for key in candidateKeys {
                if let arr = dict[key] as? [Any] { anyApps = arr; break }
                if let s = dict[key] as? String, let inner = _tryParseJsonObject(from: s) {
                    if let a = inner as? [Any] { anyApps = a; break }
                    if let d = inner as? [String: Any], let a = d["apps"] as? [Any] { anyApps = a; break }
                }
            }
            if let apps = anyApps {
                if let d = try? JSONSerialization.data(withJSONObject: ["apps": apps]),
                   let repo = try? JSONDecoder().decode(ASRepository.self, from: d),
                   !repo.apps.isEmpty {
                    return repo
                }
                if let raw = apps as? [[String: Any]] {
                    let mapped = _mapGenericAppsToAltstoreApps(raw)
                    if !mapped.isEmpty,
                       let d = try? JSONSerialization.data(withJSONObject: ["apps": mapped]),
                       let repo = try? JSONDecoder().decode(ASRepository.self, from: d) {
                        return repo
                    }
                }
            }
            // 最后手段：递归扫描整棵结构
            if let nested = findNestedArrayOfDicts(dict) {
                let mapped = _mapGenericAppsToAltstoreApps(nested)
                if !mapped.isEmpty,
                   let d = try? JSONSerialization.data(withJSONObject: ["apps": mapped]),
                   let repo = try? JSONDecoder().decode(ASRepository.self, from: d) {
                    return repo
                }
            }
            // 同时尝试解析任意字符串子节点
            for value in dict.values {
                if let s = value as? String, let inner = _tryParseJsonObject(from: s) {
                    if let repo = _decodeRepository(fromAny: inner) { return repo }
                }
            }
        }
        return nil
    }
    
    // 将常见第三方字段映射为 AltStore 兼容字段
    func _mapGenericAppsToAltstoreApps(_ rawApps: [[String: Any]]) -> [[String: Any]] {
        return rawApps.compactMap { a -> [String: Any]? in
            var out: [String: Any] = [:]
            // 名称
            out["name"] = (a["name"] as? String)
                ?? (a["title"] as? String)
                ?? (a["appName"] as? String)
            // 版本
            out["version"] = (a["version"] as? String)
                ?? (a["ver"] as? String)
                ?? (a["v"] as? String)
            // 描述
            out["versionDescription"] = (a["versionDescription"] as? String)
                ?? (a["desc"] as? String)
                ?? (a["description"] as? String)
                ?? (a["intro"] as? String)
                ?? (a["introduction"] as? String)
                ?? (a["message"] as? String)
                ?? (a["keywords"] as? String)
            // 下载链接
            out["downloadURL"] = (a["downloadURL"] as? String)
                ?? (a["url"] as? String)
                ?? (a["download"] as? String)
                ?? (a["plist"] as? String)
                ?? (a["link"] as? String)
            // 图标
            out["iconURL"] = (a["iconURL"] as? String)
                ?? (a["icon"] as? String)
                ?? (a["image"] as? String)
            // 颜色
            out["tintColor"] = (a["tintColor"] as? String)
                ?? (a["tint"] as? String)
            // 大小
            if let sizeStr = (a["size"] as? String) ?? (a["filesize"] as? String) {
                out["size"] = sizeStr
            } else if let sizeNum = a["size"] as? NSNumber {
                out["size"] = sizeNum
            }
            // 过滤关键字段缺失的项（至少需要名称或下载链接）
            let hasName = (out["name"] as? String)?.isEmpty == false
            let hasURL = (out["downloadURL"] as? String)?.isEmpty == false
            if !hasName && !hasURL { return nil }
            return out
        }
    }
}
