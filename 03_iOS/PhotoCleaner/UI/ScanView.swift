import SwiftUI

/// Màn quét: tiến độ, tạm dừng khi máy nóng, độ phủ (ảnh chưa đọc được).
struct ScanView: View {
    @ObservedObject var model: AppViewModel

    var body: some View {
        VStack(spacing: 16) {
            if model.authState == .limited {
                limitedBanner
            }
            Spacer()
            if model.isScanning {
                ProgressView(value: model.progress.fraction)
                    .padding(.horizontal, 32)
                Text("Đã phân tích \(model.progress.analyzed) / \(model.progress.total) ảnh")
                    .font(.headline)
                if model.progress.unavailable > 0 {
                    Text("\(model.progress.unavailable) ảnh chưa đọc được (có thể chỉ nằm trên iCloud)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Button("Dừng", role: .cancel) { model.cancelScan() }
                    .buttonStyle(.bordered)
            } else if model.isDetecting {
                ProgressView("Đang dựng nhóm...")
            } else {
                Text(statusText)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 24)
                Button(model.progress.phase == .idle ? "Bắt đầu quét" : "Quét tiếp") {
                    model.startScan()
                }
                .buttonStyle(.borderedProminent)
            }
            Spacer()
        }
        .padding()
    }

    private var statusText: String {
        switch model.progress.phase {
        case .pausedThermal:
            return model.progress.message ?? "Máy nóng, đã tạm dừng. Tiến độ được giữ lại."
        case .cancelled:
            return "Đã dừng. Tiến độ được giữ lại, bấm Quét tiếp để chạy tiếp."
        case .failed:
            return model.progress.message ?? "Quét lỗi."
        default:
            return "Lần quét đầu có thể mất vài chục phút với thư viện lớn. Giữ app mở và để máy sạc."
        }
    }

    private var limitedBanner: some View {
        HStack {
            Text("Bạn chỉ cho phép một phần ảnh. Kết quả chỉ gồm các ảnh đó.")
                .font(.footnote)
            Spacer()
            Button("Chọn thêm") { model.presentLimitedPicker() }
                .font(.footnote.bold())
        }
        .padding(12)
        .background(.yellow.opacity(0.2), in: RoundedRectangle(cornerRadius: 10))
    }
}
