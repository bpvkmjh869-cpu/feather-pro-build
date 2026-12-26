//
//  Repository.swift
//  Feather
//
//  Created by Lakhan Lothiyi on 19/04/2025.
//

import Foundation
import SwiftUI

// MARK: - 解锁状态枚举
public enum UnlockStatus: Sendable, Hashable {
    case unlocked          // 已解锁未过期
    case noUDID           // 未获取设备udid
    case expired          // 解锁码已到期
    case notFound         // 未查到解锁记录
    case networkError     // 网络错误
    case unknown          // 未知错误
}

// Evidently, every repo is silly, they all have slightly different formats :c
// only altstore repo (ofc) has the correct format.
// we're going to use a defensive approach and try to parse many repos.

// MARK: - Repository

public struct ASRepository: Sendable, Decodable, Hashable, Identifiable {
	// Core data
	public var id: String?
	public var name: String?

	// descriptive fields
	public var subtitle: String?
	public var description: String?
	public var website: URL?
	public var iconURL: URL?
	public var headerURL: URL?
	public var tintColor: Color?
	
	// 新格式字段
	public var message: String?
	public var sourceURL: URL?
	public var sourceicon: URL?
	public var payURL: URL?
	public var unlockURL: URL?

	// special fields
	public var patreonURL: URL?
	public var userInfo: UserInfo?

	// apps, news etc.
	public var apps: [App]
	public var featuredApps: [App.ID]?
	public var news: [News]?

	public init(from decoder: any Decoder) throws {
		print("🔍 ASRepository: 开始解码")
		let container = try decoder.container(keyedBy: CodingKeys.self)
		
		do {
			self.id = try container.decodeIfPresent(String.self, forKey: .id)
			print("🔍 ASRepository: id 解码成功: \(self.id ?? "nil")")
		} catch {
			print("🔍 ASRepository: id 解码失败: \(error)")
			self.id = nil
		}
		
		do {
			self.name = try container.decodeIfPresent(String.self, forKey: .name)
			print("🔍 ASRepository: name 解码成功: \(self.name ?? "nil")")
		} catch {
			print("🔍 ASRepository: name 解码失败: \(error)")
			self.name = nil
		}

		self.subtitle = try container.decodeIfPresent(
			String.self,
			forKey: .subtitle
		)
		self.description = try container.decodeIfPresent(
			String.self,
			forKey: .description
		)
		// 处理 URL 字段，如果无效则设为 nil
		do {
			self.website = try container.decodeIfPresent(URL.self, forKey: .website)
		} catch {
			print("🔍 ASRepository: website 解码失败: \(error)")
			self.website = nil
		}
		
		do {
			self.iconURL = try container.decodeIfPresent(URL.self, forKey: .iconURL)
		} catch {
			print("🔍 ASRepository: iconURL 解码失败: \(error)")
			self.iconURL = nil
		}
		
		do {
			self.headerURL = try container.decodeIfPresent(URL.self, forKey: .headerURL)
		} catch {
			print("🔍 ASRepository: headerURL 解码失败: \(error)")
			self.headerURL = nil
		}
		self.tintColor =
			try container.decodeIfPresent(Color.self, forKey: .tintColor)
		
		// 新格式字段解码
		self.message = try container.decodeIfPresent(String.self, forKey: .message)
		
		do {
			self.sourceURL = try container.decodeIfPresent(URL.self, forKey: .sourceURL)
		} catch {
			print("🔍 ASRepository: sourceURL 解码失败: \(error)")
			self.sourceURL = nil
		}
		
		do {
			self.sourceicon = try container.decodeIfPresent(URL.self, forKey: .sourceicon)
		} catch {
			print("🔍 ASRepository: sourceicon 解码失败: \(error)")
			self.sourceicon = nil
		}
		
		do {
			self.payURL = try container.decodeIfPresent(URL.self, forKey: .payURL)
		} catch {
			print("🔍 ASRepository: payURL 解码失败: \(error)")
			self.payURL = nil
		}
		
		do {
			self.unlockURL = try container.decodeIfPresent(URL.self, forKey: .unlockURL)
		} catch {
			print("🔍 ASRepository: unlockURL 解码失败: \(error)")
			self.unlockURL = nil
		}

		let patreonString = try container.decodeIfPresent(String.self, forKey: .patreonURL)
		
		// another case of inconsistent altstore stuff
		if
			let string = patreonString,
			!string.isEmpty,
			let url = URL(string: string)
		{
			self.patreonURL = url
		} else {
			self.patreonURL = nil
		}

		self.userInfo = try container.decodeIfPresent(
			UserInfo.self,
			forKey: .userInfo
		)

		do {
			let decodedApps = try container.decodeIfPresent([App].self, forKey: .apps)
			print("🔍 ASRepository: apps 解码成功，数量: \(decodedApps?.count ?? 0)")
			self.apps = decodedApps ?? []
			if self.apps.isEmpty {
				print("🔍 ASRepository: apps 为空或不存在（已放宽，不再抛错）")
			} else {
				print("🔍 ASRepository: apps 设置成功，数量: \(self.apps.count)")
			}
		} catch {
			print("🔍 ASRepository: apps 解码失败: \(error)（已放宽，设置为空数组）")
			self.apps = []
		}
		self.featuredApps =
			try container.decodeIfPresent([App.ID].self, forKey: .featuredApps) ?? []
		self.news = try container.decodeIfPresent([News].self, forKey: .news) ?? []
	}

	public enum CodingKeys: String, CodingKey {
		case id = "identifier"
		case name,
			 subtitle,
			 description,
			 website,
			 patreonURL,
			 userInfo,
			 iconURL,
			 headerURL,
			 tintColor,
			 message,
			 sourceURL,
			 sourceicon,
			 payURL,
			 unlockURL,
			 apps,
			 featuredApps,
			 news
	}
	
	public var currentIconURL: URL? {
		sourceicon ?? iconURL ?? apps.first?.iconURL
	}

	//	func encode(to encoder: any Encoder) throws {
	//		var container = encoder.container(keyedBy: CodingKeys.self)
	//		try container.encode(id, forKey: .id)
	//		try container.encode(name, forKey: .name)
	//
	//		try container.encodeIfPresent(subtitle, forKey: .subtitle)
	//		try container.encodeIfPresent(description, forKey: .description)
	//		try container.encodeIfPresent(website, forKey: .website)
	//
	//		try container.encodeIfPresent(patreonURL, forKey: .patreonURL)
	//		try container.encodeIfPresent(userInfo, forKey: .userInfo)
	//
	//		try container.encodeIfPresent(apps, forKey: .apps)
	//		try container.encodeIfPresent(featuredApps, forKey: .featuredApps)
	//		try container.encodeIfPresent(news, forKey: .news)
	//	}
}

// MARK: - App

extension ASRepository {
	public struct App: Sendable, Decodable, Hashable, Identifiable {
		public var uuid = UUID()
		
		public var id: String?
		public var name: String?

		public var subtitle: String?
		public var description: String?

		public var developer: String?

		public var versions: [Version]?

		public var version: String?

		public var versionDate: DateParsed?

		public var versionDescription: String?

		public var downloadURL: URL?

		public var localizedDescription: String?

		public var iconURL: URL?

		public var tintColor: Color?

		public var size: Int64?

		public var category: String?

		public var beta: Bool?

		public var permissions: [Permission]?

		public var appPermissions: AppPermissions?

		public var screenshots: Screenshots?

		public var screenshotURLs: [URL]?
		
		public var marketplaceID: String?
		
		// 新格式字段
		public var lock: String?
		public var isLanZouCloud: String?
		
		// 解锁状态（运行时计算）
		public var unlockStatus: UnlockStatus = .unknown
		public var isUnlocked: Bool {
			return lock != "1" || unlockStatus == .unlocked
		}

		public struct Screenshots: Decodable, Hashable, Sendable {
			public var iPhone: [URL]?
			public var iPad: [URL]?

			public init(from decoder: any Decoder) throws {
				// theres a bunch of ways this shit can be formatted
				// 1. an array of urls (strings)
				// 2. an array of dictionaries that contain url, width, height.
				// 3. a mix of 1 and 2, having urls or dictionaries
				// 4. a dictionary with properties for iphone and ipad, which are arrays of above types

				#warning("implement screenshots decoding")

				self.iPad = []
				self.iPhone = []
			}

			public enum CodingKeys: String, CodingKey {
				case iPhone = "iphone"
				case iPad = "ipad"
				case url
			}
		}

		public init(from decoder: any Decoder) throws {
			print("🔍 ASRepository.App: 开始解码")
			let container = try decoder.container(keyedBy: CodingKeys.self)
			
			do {
				self.id = try container.decodeIfPresent(String.self, forKey: .id)
				print("🔍 ASRepository.App: id 解码成功: \(self.id ?? "nil")")
			} catch {
				print("🔍 ASRepository.App: id 解码失败: \(error)")
				// 如果 bundleIdentifier 不存在，尝试使用 name 作为 id
				if let name = try? container.decodeIfPresent(String.self, forKey: .name) {
					self.id = name
					print("🔍 ASRepository.App: 使用 name 作为 id: \(name)")
				} else {
					self.id = nil
				}
			}
			
			do {
				self.name = try container.decodeIfPresent(String.self, forKey: .name)
				print("🔍 ASRepository.App: name 解码成功: \(self.name ?? "nil")")
			} catch {
				print("🔍 ASRepository.App: name 解码失败: \(error)")
				self.name = nil
			}

			self.subtitle = try container.decodeIfPresent(
				String.self,
				forKey: .subtitle
			)
			self.description = try container.decodeIfPresent(
				String.self,
				forKey: .description
			)

			self.developer = try container.decodeIfPresent(String.self, forKey: .developer)

			self.versions = try container.decodeIfPresent(
				[Version].self,
				forKey: .versions
			)

			self.version = try container.decodeIfPresent(
				String.self,
				forKey: .version
			)

			self.versionDate = try container.decodeIfPresent(
				DateParsed.self,
				forKey: .versionDate
			)

			self.versionDescription = try container.decodeIfPresent(
				String.self,
				forKey: .versionDescription
			)

			// 处理 downloadURL，如果为空字符串则设为 nil
			if let downloadURLString = try container.decodeIfPresent(String.self, forKey: .downloadURL),
			   !downloadURLString.isEmpty {
				self.downloadURL = URL(string: downloadURLString)
			} else {
				self.downloadURL = nil
			}

			self.localizedDescription =
				try container.decodeIfPresent(
					String.self,
					forKey: .localizedDescription
				)

			// 处理 iconURL，如果无效则设为 nil
			do {
				self.iconURL = try container.decodeIfPresent(URL.self, forKey: .iconURL)
			} catch {
				print("🔍 ASRepository.App: iconURL 解码失败: \(error)")
				self.iconURL = nil
			}

			self.tintColor =
				try container.decodeIfPresent(Color.self, forKey: .tintColor)

			self.size =
				(try? container.decodeIfPresent(Int64.self, forKey: .size))
				?? (try? container.decodeIfPresent(String.self, forKey: .size))
				.flatMap { 
					if let intValue = Int64($0) {
						return intValue
					} else if let doubleValue = Double($0) {
						// 安全转换：检查是否超出Int64范围
						guard doubleValue <= Double(Int64.max) && doubleValue >= Double(Int64.min) else {
							return nil
						}
						return Int64(doubleValue)
					}
					return nil
				}

			self.category = try container.decodeIfPresent(
				String.self,
				forKey: .category
			)

			self.beta =
				(try? container.decodeIfPresent(Bool.self, forKey: .beta)) ?? false

			self.permissions = try container.decodeIfPresent(
				[Permission].self,
				forKey: .permissions
			)
			self.appPermissions = try container.decodeIfPresent(
				AppPermissions.self,
				forKey: .appPermissions
			)

			self.screenshots = try container.decodeIfPresent(
				Screenshots.self,
				forKey: .screenshots
			)

			self.screenshotURLs =
				try container.decodeIfPresent([URL].self, forKey: .screenshotURLs)
			
			// 新格式字段解码
			self.lock = try container.decodeIfPresent(String.self, forKey: .lock)
			self.isLanZouCloud = try container.decodeIfPresent(String.self, forKey: .isLanZouCloud)
			
			if
				let marketplaceID = try container.decodeIfPresent(String.self, forKey: .marketplaceID),
				!marketplaceID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
			{
				throw NSError(
					domain: "FeatherSources",
					code: 112789, userInfo: [NSLocalizedDescriptionKey: "AltStore PAL repositories aren't supported: \(id ?? "")"]
				)
			}
		}

		//		func encode(to encoder: any Encoder) throws {
		//			var container = encoder.container(keyedBy: CodingKeys.self)
		//			try container.encode(id, forKey: .id)
		//			try container.encode(name, forKey: .name)
		//
		//			try container.encodeIfPresent(subtitle, forKey: .subtitle)
		//			try container.encodeIfPresent(description, forKey: .description)
		//
		//			try container.encode(developer, forKey: .developer)
		//
		//			try container.encode(versions, forKey: .versions)
		//
		//			try container.encode(version, forKey: .version)
		//
		//			try container.encode(versionDate, forKey: .versionDate)
		//
		//			try container.encodeIfPresent(versionDescription, forKey: .versionDescription)
		//
		//			try container.encode(downloadURL, forKey: .downloadURL)
		//
		//			try container.encode(localizedDescription, forKey: .localizedDescription)
		//
		//			try container.encode(iconURL, forKey: .iconURL)
		//
		//			try container.encodeIfPresent(tintColor, forKey: .tintColor)
		//
		//			if let size = size {
		//				try container.encode(size, forKey: .size)
		//			}
		//
		//			try container.encode(category, forKey: .category)
		//			try container.encode(beta, forKey: .beta)
		//
		//			// try container.encode(permissions, forKey: .permissions)
		//			// try container.encode(appPermissions, forKey: .appPermissions)
		//
		//			try container.encode(screenshots, forKey: .screenshots)
		//		}

		public enum CodingKeys: String, CodingKey {
			case id = "bundleIdentifier"
			case name, subtitle, description
			case developer = "developerName"
			case versions, version, versionDate, versionDescription, downloadURL,
				localizedDescription, iconURL, tintColor, size, category, beta
			case permissions, appPermissions
			case screenshots, screenshotURLs
			case marketplaceID
			case lock, isLanZouCloud
		}
		
		public var currentAppVersion: Version? {
			versions?.first
		}
		
		public var currentName: String {
			var name = name ?? "Unknown"
			// additional check for blank names
			if name.isEmpty { name = "Unknown" }
			
			if let id, id.hasSuffix("Beta") {
				name += " (BETA)"
			}
			
			return name
		}
		
		public var currentVersion: String? {
			currentAppVersion?.version ?? version
		}
		
		public var currentDownloadUrl: URL? {
			currentAppVersion?.downloadURL ?? downloadURL
		}
		
		public var currentDate: DateParsed? {
			currentAppVersion?.date ?? versionDate
		}
		
		public var currentDescription: String? {
			versionDescription ?? subtitle ?? localizedDescription
		}
		
		// "UNIQUE" hahaha
		public var currentUniqueId: String {
			"\(id ?? uuid.uuidString).\(downloadURL?.absoluteString ?? uuid.uuidString)"
		}

		public struct Version: Decodable, Hashable, Identifiable, Comparable, Sendable {
			public var id: String { version + (build ?? "") }
			public var version: String
			public var build: String?
			public var date: DateParsed?
			public var localizedDescription: String?
			public var downloadURL: URL?
			public var size: UInt?
			public var minOSVersion: OSVersion?

			public init(from decoder: any Decoder) throws {
				let container = try decoder.container(keyedBy: CodingKeys.self)
				self.version = try container.decode(String.self, forKey: .version)
				self.build = try container.decodeIfPresent(
					String.self,
					forKey: .build
				)
				self.date = try? container.decodeIfPresent(
					DateParsed.self,
					forKey: .date
				)
				self.localizedDescription =
					try container.decodeIfPresent(
						String.self,
						forKey: .localizedDescription
					)
				self.downloadURL = try container.decodeIfPresent(
					URL.self,
					forKey: .downloadURL
				)
				self.size =
					(try? container.decodeIfPresent(UInt.self, forKey: .size))
					?? (try? container.decodeIfPresent(String.self, forKey: .size))
					.flatMap { 
						if let uintValue = UInt($0) {
							return uintValue
						} else if let doubleValue = Double($0) {
							// 安全转换：检查是否超出UInt范围
							guard doubleValue <= Double(UInt.max) && doubleValue >= 0 else {
								return nil
							}
							return UInt(doubleValue)
						}
						return nil
					}
				self.minOSVersion = try container.decodeIfPresent(
					OSVersion.self,
					forKey: .minOSVersion
				)
			}

			static public func < (lhs: Self, rhs: Self) -> Bool {
				// compare id
				lhs.id < rhs.id
			}

			public enum CodingKeys: String, CodingKey {
				case version
				case build = "buildVersion"
				case date, localizedDescription, downloadURL, size, minOSVersion
			}
		}
	}
}

// MARK: - News

extension ASRepository {
	public struct News: Sendable, Decodable, Hashable, Identifiable {
		public var id: String
		public var title: String
		public var caption: String
		public var tintColor: Color?
		public var imageURL: URL?
		public var url: URL?
		public var appID: App.ID?
		public var date: DateParsed?
		public var notify: Bool

		public init(from decoder: any Decoder) throws {
			let container = try decoder.container(keyedBy: CodingKeys.self)
			self.id = try container.decode(String.self, forKey: .id)
			self.title = try container.decode(String.self, forKey: .title)
			self.caption = try container.decode(String.self, forKey: .caption)
			self.tintColor = try container.decodeIfPresent(
				Color.self,
				forKey: .tintColor
			)
			self.imageURL = try container.decodeIfPresent(URL.self, forKey: .imageURL)
			self.url = try container.decodeIfPresent(URL.self, forKey: .url)
			self.appID = try container.decodeIfPresent(App.ID.self, forKey: .appID)
			self.date = try container.decodeIfPresent(DateParsed.self, forKey: .date)
			self.notify =
				try container.decodeIfPresent(Bool.self, forKey: .notify) ?? false
		}

		public enum CodingKeys: String, CodingKey {
			case id = "identifier"
			case title, caption, tintColor, imageURL, url, appID, date, notify
		}
	}
}

extension ASRepository {
	public struct Permission: Decodable, Hashable, Sendable {
		public var type: String
		public var usageDescription: String
	}
}

extension ASRepository {
	public struct AppPermissions: Decodable, Hashable, Sendable {
		public var entitlements: [Entitlement]?
		public var privacy: [Privacy]?

		public struct Entitlement: Decodable, Hashable, Sendable {
			public var name: String

			public init(from decoder: any Decoder) throws {
				let container = try decoder.singleValueContainer()
				self.name = try container.decode(String.self)
			}
		}

		public struct Privacy: Decodable, Hashable, Sendable {
			public var name: String
			public var usageDescription: String
		}

		public struct PrivacyDictionary: Decodable, Hashable, Sendable {
			private var _permissions: [String: String]
			
			public var privacyArray: [Privacy] {
				_permissions.map { Privacy(name: $0.key, usageDescription: $0.value) }
			}
			
			public init(from decoder: any Decoder) throws {
				let container = try decoder.singleValueContainer()
				self._permissions = try container.decode([String: String].self)
			}
		}

		public init(from decoder: any Decoder) throws {
			let container = try decoder.container(keyedBy: CodingKeys.self)
			self.entitlements = try? container.decodeIfPresent(
				[Entitlement].self,
				forKey: .entitlements
			)
			// some people are silly and are using empty dictionaries instead of empty arrays so lets ignore decoding errors
			self.privacy = try? container.decodeIfPresent(
				[Privacy].self,
				forKey: .privacy
			)
			// lets not ignore the silly people
			if self.privacy == nil {
				if let privacyDict = try? container.decodeIfPresent(
					PrivacyDictionary.self,
					forKey: .privacy
				) {
					self.privacy = privacyDict.privacyArray
				}
			}
		}

		public enum CodingKeys: String, CodingKey {
			case entitlements
			case privacy
		}
	}
}

extension ASRepository {
	public struct UserInfo: Decodable, Hashable, Sendable {
		public var patreonAccessToken: String?
	}
}

// MARK: - DateParsed

// everyone keeps using different formats for dates, even altstore

// taken from meret
public struct DateParsed: Codable, Equatable, Hashable, Comparable, Sendable {
	public let date: Date
	public let rawDate: RawDate
	
	public enum RawDate: Decodable, Hashable, Sendable {
		case number(Double)
		case string(String)
	}
	
	// ISO8601 formatters (more accurate for machine-generated dates)
	private static let isoFormatters: [ISO8601DateFormatter] = [
		{
			let formatter = ISO8601DateFormatter()
			formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
			return formatter
		}(),
		{
			let formatter = ISO8601DateFormatter()
			formatter.formatOptions = [.withInternetDateTime]
			return formatter
		}()
	]
	
	// legacy formatters
	private static let formatters: [DateFormatter] = {
		let locale = Locale(identifier: "en_US_POSIX")
		let tz = TimeZone(secondsFromGMT: 0)
		
		return [
			"yyyy-MM-dd'T'HH:mm:ss.SSSZ",
			"yyyy-MM-dd'T'HH:mm:ssZ",
			"yyyy-MM-dd'T'HH:mm:ss",
			"yyyy-MM-dd",
			"EEE, dd MMM yyyy HH:mm:ss zzz", // RFC1123
			"EEE MMM dd HH:mm:ss Z yyyy",    // Twitter
			"yyyy-MM-dd HH:mm:ss",
		].map {
			let formatter = DateFormatter()
			formatter.dateFormat = $0
			formatter.locale = locale
			formatter.timeZone = tz
			return formatter
		}
	}()
	
	public init(from decoder: Decoder) throws {
		let container = try decoder.singleValueContainer()
		
		// prevent nil
		if container.decodeNil() {
			throw DecodingError.valueNotFound(
				Date.self,
				.init(
					codingPath: decoder.codingPath,
					debugDescription: "Found nil for date. Mark the date optional."
				)
			)
		}
		
		// timestamp (e.g., 1699999999.0)
		if let timestamp = try? container.decode(Double.self) {
			self.date = Date(timeIntervalSince1970: timestamp)
			self.rawDate = .number(timestamp)
			return
		}
		
		// string formats
		let dateString = try container.decode(String.self).trimmingCharacters(in: .whitespacesAndNewlines)
		self.rawDate = .string(dateString)
		
		// ISO8601 formatters
		for formatter in Self.isoFormatters {
			if let date = formatter.date(from: dateString) {
				self.date = date
				return
			}
		}
		
		// legacy formatters
		for formatter in Self.formatters {
			if let date = formatter.date(from: dateString) {
				self.date = date
				return
			}
		}
		
		// numeric timestamp string
		if let timestamp = Double(dateString) {
			self.date = Date(timeIntervalSince1970: timestamp)
			return
		}
		
		throw DecodingError.dataCorruptedError(
			in: container,
			debugDescription: "Failed to decode date from: \(dateString)"
		)
	}
	
	public func encode(to encoder: Encoder) throws {
		var container = encoder.singleValueContainer()
		try container.encode(date)
	}
	
	public static func == (lhs: Self, rhs: Self) -> Bool {
		lhs.date == rhs.date
	}
	
	public static func < (lhs: Self, rhs: Self) -> Bool {
		lhs.date < rhs.date
	}
}


public struct OSVersion: Decodable, Hashable, CustomStringConvertible, Sendable {
	public var description: String {
		return "\(majorVersion).\(minorVersion).\(patchVersion)"
	}

	public var majorVersion: UInt
	public var minorVersion: UInt
	public var patchVersion: UInt

	public init(from decoder: any Decoder) throws {
		let container = try decoder.singleValueContainer()
		let versionString = try container.decode(String.self)

		let components = versionString.split(separator: ".").compactMap { UInt($0) }

		self.majorVersion = components[safe: 0] ?? 0
		self.minorVersion = components[safe: 1] ?? 0
		self.patchVersion = components[safe: 2] ?? 0
	}
}
