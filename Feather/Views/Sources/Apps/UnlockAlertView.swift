import SwiftUI
import AltSourceKit

extension View {
    func cornerRadius(_ radius: CGFloat, corners: UIRectCorner) -> some View {
        clipShape(RoundedCorner(radius: radius, corners: corners))
    }
}

struct RoundedCorner: Shape {
    var radius: CGFloat = .infinity
    var corners: UIRectCorner = .allCorners

    func path(in rect: CGRect) -> Path {
        let path = UIBezierPath(
            roundedRect: rect,
            byRoundingCorners: corners,
            cornerRadii: CGSize(width: radius, height: radius)
        )
        return Path(path.cgPath)
    }
}

struct UnlockAlertView: View {
    let app: ASRepository.App
    let source: ASRepository?
    @Binding var isPresented: Bool
    @State private var unlockCode = ""
    @State private var isUnlocking = false
    @State private var keyboardHeight: CGFloat = 0
    
    let onUnlock: (String) -> Void
    let onGetUnlockCode: () -> Void
    
    var body: some View {
        ZStack {
            // 背景遮罩 - 设置最高层级
            Color.black.opacity(0.3)
                .ignoresSafeArea(.all)
                .zIndex(9999)
                .onTapGesture {
                    isPresented = false
                }
            
            // 弹窗内容 - 居中显示，设置最高层级，响应键盘
            VStack(spacing: 16) {
                // 标题和取消按钮
                HStack {
                    Spacer()
                    Button(action: {
                        isPresented = false
                    }) {
                        Image(systemName: "xmark")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundColor(.secondary)
                            .frame(width: 24, height: 24)
                    }
                }
                
                // 标题
                Text("解锁软件源")
                    .font(.title3)
                    .fontWeight(.semibold)
                    .foregroundColor(.primary)
                
                // 说明文字
                Text("软件源解锁与秒签无任何关系，请自己确认源的有效性，请勿添加非法应用源。")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                
                // 解锁码输入区域
                VStack(alignment: .leading, spacing: 6) {
                    Text("解锁码")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundColor(.primary)
                    
                    TextField("请输入解锁码", text: $unlockCode)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                        .autocapitalization(.allCharacters)
                        .disableAutocorrection(true)
                        .font(.subheadline)
                }
                .padding(.horizontal, 12)
                
                // 按钮组
                VStack(spacing: 8) {
                    // 解锁按钮
                    Button(action: {
                        if !unlockCode.isEmpty {
                            isUnlocking = true
                            onUnlock(unlockCode)
                        }
                    }) {
                        HStack {
                            Image(systemName: "lock.fill")
                                .foregroundColor(.primary)
                            Text(isUnlocking ? "解锁中..." : "解锁")
                                .fontWeight(.medium)
                                .foregroundColor(.primary)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(Color(.systemGray6))
                        .cornerRadius(6)
                    }
                    .disabled(unlockCode.isEmpty || isUnlocking)
                    
                    // 购买解锁码按钮
                    Button(action: {
                        onGetUnlockCode()
                    }) {
                        HStack {
                            Image(systemName: "cart.fill")
                                .foregroundColor(.blue)
                            Text("购买解锁码")
                                .fontWeight(.medium)
                                .foregroundColor(.blue)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(Color(.systemGray6))
                        .cornerRadius(6)
                    }
                }
                .padding(.horizontal, 12)
            }
            .padding(.vertical, 20)
            .padding(.horizontal, 16)
            .background(Color(.systemBackground))
            .cornerRadius(12)
            .shadow(radius: 15)
            .padding(.horizontal, 40)
            .zIndex(10000) // 确保弹窗内容在背景遮罩之上
            .offset(y: -keyboardHeight / 2) // 根据键盘高度向上移动
        }
        .zIndex(10002) // 确保整个弹窗组件在最顶层
        .onAppear {
            print("🔍 UnlockAlertView: 弹窗已显示")
            unlockCode = ""
            isUnlocking = false
            _setupKeyboardObservers()
        }
        .onDisappear {
            _removeKeyboardObservers()
        }
    }
    
    // MARK: - Keyboard Handling
    private func _setupKeyboardObservers() {
        NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillShowNotification,
            object: nil,
            queue: .main
        ) { notification in
            if let keyboardFrame = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect {
                withAnimation(.easeInOut(duration: 0.3)) {
                    keyboardHeight = keyboardFrame.height
                }
            }
        }
        
        NotificationCenter.default.addObserver(
            forName: UIResponder.keyboardWillHideNotification,
            object: nil,
            queue: .main
        ) { _ in
            withAnimation(.easeInOut(duration: 0.3)) {
                keyboardHeight = 0
            }
        }
    }
    
    private func _removeKeyboardObservers() {
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillShowNotification, object: nil)
        NotificationCenter.default.removeObserver(self, name: UIResponder.keyboardWillHideNotification, object: nil)
    }
}

#Preview {
    UnlockAlertView(
        app: try! JSONDecoder().decode(ASRepository.App.self, from: """
        {
            "name": "测试应用",
            "bundleIdentifier": "com.test.app",
            "version": "1.0",
            "lock": "1",
            "downloadURL": "",
            "iconURL": "https://example.com/icon.png"
        }
        """.data(using: .utf8)!),
        source: nil as ASRepository?,
        isPresented: .constant(true),
        onUnlock: { _ in },
        onGetUnlockCode: { }
    )
}
