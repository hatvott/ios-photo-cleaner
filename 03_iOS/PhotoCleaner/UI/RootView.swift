import SwiftUI
import UIKit

struct RootView: View {
    @StateObject private var model: AppViewModel
    @Environment(\.scenePhase) private var scenePhase

    init(env: AppEnvironment) {
        _model = StateObject(wrappedValue: AppViewModel(env: env))
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.hasAccess {
                    if model.result != nil {
                        ResultsView(model: model)
                    } else {
                        ScanView(model: model)
                    }
                } else {
                    PermissionView(model: model)
                }
            }
            .navigationTitle("Dọn ảnh")
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:
                model.refreshAuthState()
            case .background:
                BackgroundScan.schedule()
            default:
                break
            }
        }
        .alert("Có lỗi", isPresented: Binding(
            get: { model.errorMessage != nil },
            set: { if !$0 { model.errorMessage = nil } }
        )) {
            Button("Đóng", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

/// Màn xin quyền. Giải thích trước khi hệ thống hiện hộp thoại.
struct PermissionView: View {
    @ObservedObject var model: AppViewModel

    var body: some View {
        VStack(spacing: 16) {
            Image(systemName: "photo.on.rectangle.angled")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
            Text("Cần quyền truy cập ảnh")
                .font(.title2.bold())
            Text("Ứng dụng tìm ảnh trùng, ảnh mờ và ảnh chụp màn hình ngay trên máy của bạn. Ảnh không được gửi đi đâu. Bạn xem trước và tự chọn ảnh cần xóa.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
            switch model.authState {
            case .denied, .restricted:
                Text("Quyền đang bị tắt. Hãy bật trong Cài đặt.")
                    .foregroundStyle(.secondary)
                Button("Mở Cài đặt") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent)
            default:
                Button("Cho phép truy cập ảnh") {
                    Task { await model.requestPermission() }
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(24)
    }
}
