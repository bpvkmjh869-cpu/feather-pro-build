//
//  UDIDAcquisitionView.swift
//  Feather
//
//  兼容保留的 UDID 获取视图：出现即直接跳转 Safari，不再展示说明/询问页。
//

import SwiftUI

struct UDIDAcquisitionView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var _hasStarted = false

    var body: some View {
        VStack(spacing: 18) {
            ProgressView()
            Text("正在打开 Safari 获取 UDID")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(UIColor.systemGroupedBackground))
        .onAppear {
            guard !_hasStarted else { return }
            _hasStarted = true
            UDIDAcquisitionService.shared.start()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                dismiss()
            }
        }
    }
}
