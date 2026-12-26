//
//  FileEntry.swift
//  Feather
//
//  Created by AI Assistant on 2025-01-27.
//

import Foundation
import SwiftUI

struct FileEntry {
    let url: URL
    let isDirectory: Bool
    let name: String
    let size: Int64
    let date: Date?
    let childrenCount: Int
    
    var path: String { url.path }
    
    init(url: URL) {
        self.url = url
        let res = try? url.resourceValues(forKeys: [.isDirectoryKey, .contentModificationDateKey])
        self.isDirectory = res?.isDirectory ?? false
        self.name = url.lastPathComponent
        self.date = res?.contentModificationDate
        if isDirectory {
            let count = (try? FileManager.default.contentsOfDirectory(atPath: url.path).count) ?? 0
            self.childrenCount = count
            self.size = 0
        } else {
            self.childrenCount = 0
            self.size = (try? (url as NSURL).resourceValues(forKeys: [.fileSizeKey]))?[.fileSizeKey] as? Int64 ?? 0
        }
    }
    
    var sizeText: String {
        guard !isDirectory else { return "" }
        return ByteCountFormatter.string(fromByteCount: size, countStyle: .file)
    }
    
    var dateText: String {
        guard let d = date else { return "" }
        let f = DateFormatter()
        f.dateFormat = "yyyy/MM/dd HH:mm"
        return f.string(from: d)
    }
    
    var isArchive: Bool {
        let ext = url.pathExtension.lowercased()
        return ["zip","tar","gz","bz2","xz","lzma"].contains(ext)
    }
    
    var isTextFile: Bool {
        return url.isTextFile
    }
    
    var isImageFile: Bool {
        let ext = url.pathExtension.lowercased()
        return ["jpg", "jpeg", "png", "gif", "bmp", "tiff", "webp", "heic", "heif", "svg"].contains(ext)
    }
    
    var isVideoFile: Bool {
        let ext = url.pathExtension.lowercased()
        return ["mp4", "mov", "avi", "mkv", "wmv", "flv", "webm", "m4v"].contains(ext)
    }
    
    var iconName: String {
        if isDirectory {
            return "folder.fill"
        }
        
        let ext = url.pathExtension.lowercased()
        switch ext {
        // App files
        case "ipa":
            return "square.and.arrow.down.on.square"
        case "app", "appex":
            return "app.badge"
            
        // Archive files
        case "zip", "rar", "7z", "tar", "gz", "bz2", "xz", "lzma":
            return "doc.zipper"
            
        // Document files
        case "pdf":
            return "doc.richtext.fill"
        case "doc", "docx":
            return "doc.text.fill"
        case "xls", "xlsx":
            return "tablecells.fill"
        case "ppt", "pptx":
            return "rectangle.stack.fill"
        case "txt", "rtf", "md":
            return "doc.plaintext.fill"
        case "pages":
            return "doc.richtext"
        case "numbers":
            return "tablecells"
        case "key":
            return "rectangle.stack"
            
        // Image files
        case "jpg", "jpeg", "png", "gif", "bmp", "tiff", "webp", "heic", "heif":
            return "photo.fill"
        case "svg":
            return "photo.artframe"
        case "psd", "ai":
            return "photo.stack.fill"
            
        // Video files
        case "mp4", "mov", "avi", "mkv", "wmv", "flv", "webm", "m4v":
            return "video.fill"
        case "mp3", "wav", "aac", "flac", "ogg", "m4a":
            return "music.note"
            
        // Code files
        case "swift", "py", "js", "ts", "html", "css", "php", "java", "cpp", "c", "h", "m", "mm":
            return "chevron.left.forwardslash.chevron.right"
        case "json", "xml", "plist", "yaml", "yml":
            return "curlybraces"
        case "sh", "bash", "zsh", "fish":
            return "terminal.fill"
            
        // System files
        case "deb":
            return "gear.circle.fill"
        case "dmg", "pkg", "iso":
            return "externaldrive.fill"
        case "mobileprovision", "p12", "cer", "crt", "pem":
            return "lock.doc.fill"
        case "plist":
            return "list.bullet.rectangle.fill"
            
        // Data files
        case "csv":
            return "tablecells.fill"
        case "sql", "db", "sqlite":
            return "cylinder.fill"
        case "log":
            return "doc.text.magnifyingglass"
            
        // Font files
        case "ttf", "otf", "woff", "woff2":
            return "textformat"
            
        // Default
        default:
            return "doc.fill"
        }
    }
    
    var iconColor: Color {
        if isDirectory {
            return .accentColor
        }
        
        let ext = url.pathExtension.lowercased()
        switch ext {
        // App files
        case "ipa":
            return .primary
        case "app", "appex":
            return .blue
            
        // Archive files
        case "zip", "rar", "7z", "tar", "gz", "bz2", "xz", "lzma":
            return .orange
            
        // Document files
        case "pdf", "doc", "docx", "xls", "xlsx", "ppt", "pptx", "txt", "rtf", "md", "pages", "numbers", "key":
            return .red
            
        // Image files
        case "jpg", "jpeg", "png", "gif", "bmp", "tiff", "webp", "heic", "heif", "svg", "psd", "ai":
            return .green
            
        // Video files
        case "mp4", "mov", "avi", "mkv", "wmv", "flv", "webm", "m4v":
            return .purple
            
        // Audio files
        case "mp3", "wav", "aac", "flac", "ogg", "m4a":
            return .pink
            
        // Code files
        case "swift", "py", "js", "ts", "html", "css", "php", "java", "cpp", "c", "h", "m", "mm", "json", "xml", "plist", "yaml", "yml", "sh", "bash", "zsh", "fish":
            return .indigo
            
        // System files
        case "deb", "dmg", "pkg", "iso", "mobileprovision", "p12", "cer", "crt", "pem":
            return .gray
            
        // Data files
        case "csv", "sql", "db", "sqlite", "log":
            return .brown
            
        // Font files
        case "ttf", "otf", "woff", "woff2":
            return .cyan
            
        // Default
        default:
            return .secondary
        }
    }
    
    static func sorter(lhs: FileEntry, rhs: FileEntry) -> Bool {
        if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory && !rhs.isDirectory }
        return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
    }
}
