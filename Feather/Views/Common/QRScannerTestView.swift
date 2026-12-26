import SwiftUI
import AVFoundation

struct QRScannerTestView: View {
    @State private var isPresented = false
    @State private var scannedCode: String = ""
    @State private var isScanning = false
    
    var body: some View {
        VStack(spacing: 20) {
            Text("二维码扫描测试")
                .font(.title)
                .fontWeight(.bold)
            
            if !scannedCode.isEmpty {
                VStack(spacing: 10) {
                    Text("扫描结果:")
                        .font(.headline)
                    
                    Text(scannedCode)
                        .font(.body)
                        .foregroundColor(.blue)
                        .padding()
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(8)
                }
            }
            
            Button("开始扫描") {
                isPresented = true
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            
            Button("清除结果") {
                scannedCode = ""
            }
            .buttonStyle(.bordered)
            
            Spacer()
        }
        .padding()
        .sheet(isPresented: $isPresented) {
            QRScannerView { code in
                // 安全处理可选类型
                if let validCode = code {
                    scannedCode = validCode
                } else {
                    scannedCode = "扫描失败"
                }
                isPresented = false
            }
        }
    }
}

#Preview {
    QRScannerTestView()
}
