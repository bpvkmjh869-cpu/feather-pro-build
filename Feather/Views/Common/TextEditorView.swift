//
//  TextEditorView.swift
//  Feather
//

import SwiftUI

struct TextEditorView: View {
    let fileURL: URL
    @State private var content: String = ""
    @State private var isEditing: Bool = false
    @State private var hasChanges: Bool = false
    @State private var showingSaveAlert: Bool = false
    @State private var showingErrorAlert: Bool = false
    @State private var errorMessage: String = ""
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                if isEditing {
                    TextEditor(text: $content)
                        .font(.system(.body, design: .monospaced))
                        .padding()
                        .onChange(of: content) { _ in
                            hasChanges = true
                        }
                } else {
                    ScrollView {
                        Text(content)
                            .font(.system(.body, design: .monospaced))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding()
                    }
                }
            }
            .navigationTitle(fileURL.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("关闭") {
                        if hasChanges {
                            showingSaveAlert = true
                        } else {
                            dismiss()
                        }
                    }
                }
                
                ToolbarItem(placement: .navigationBarTrailing) {
                    if isEditing {
                        Button("保存") {
                            saveFile()
                        }
                        .disabled(!hasChanges)
                    } else {
                        Button("编辑") {
                            isEditing = true
                        }
                    }
                }
            }
        }
        .onAppear {
            loadFile()
        }
        .alert("保存更改", isPresented: $showingSaveAlert) {
            Button("保存") {
                saveFile()
                dismiss()
            }
            Button("不保存", role: .destructive) {
                dismiss()
            }
            Button("取消", role: .cancel) { }
        } message: {
            Text("文件已修改，是否保存更改？")
        }
        .alert("错误", isPresented: $showingErrorAlert) {
            Button("确定") { }
        } message: {
            Text(errorMessage)
        }
    }
    
    private func loadFile() {
        do {
            let data = try Data(contentsOf: fileURL)
            if let text = String(data: data, encoding: .utf8) {
                content = text
            } else {
                // 尝试其他编码
                if let text = String(data: data, encoding: .ascii) {
                    content = text
                } else {
                    content = "无法读取文件内容（编码不支持）"
                }
            }
        } catch {
            errorMessage = "读取文件失败：\(error.localizedDescription)"
            showingErrorAlert = true
        }
    }
    
    private func saveFile() {
        do {
            let data = content.data(using: .utf8) ?? Data()
            try data.write(to: fileURL)
            hasChanges = false
            isEditing = false
        } catch {
            errorMessage = "保存文件失败：\(error.localizedDescription)"
            showingErrorAlert = true
        }
    }
}

// MARK: - Text File Detection Helper
extension URL {
    var isTextFile: Bool {
        let ext = pathExtension.lowercased()
        let textExtensions = [
            "txt", "md", "rtf", "log", "json", "xml", "plist", "yaml", "yml",
            "swift", "py", "js", "ts", "html", "css", "php", "java", "cpp", "c", "h", "m", "mm",
            "sh", "bash", "zsh", "fish", "sql", "csv", "ini", "cfg", "conf"
        ]
        return textExtensions.contains(ext)
    }
}
