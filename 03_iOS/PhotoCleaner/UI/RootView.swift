import SwiftUI

/// Gốc giao diện: chưa có quyền ảnh -> Onboarding; có quyền (đủ hoặc Limited) -> Dashboard.
/// Sở hữu AppViewModel và chia sẻ qua environment. StoreService/DeletionQuota do App tạo và đưa vào environment.
struct RootView: View {
    @StateObject private var model: AppViewModel
    @Environment(\.scenePhase) private var scenePhase

    init(env: AppEnvironment) {
        _model = StateObject(wrappedValue: AppViewModel(env: env))
    }

    var body: some View {
        Group {
            if model.hasAccess || model.onboardingSkipped {
                DashboardView()
            } else {
                OnboardingView()
            }
        }
        .environmentObject(model)
        #if DEBUG
        .onAppear {
            // Chạy thử trên Simulator (ci/smoke_sim.sh): ghi trạng thái quyền ảnh ra log hệ thống để CI đọc.
            if ProcessInfo.processInfo.arguments.contains("-smokeAutoScan") {
                NSLog("SMOKE authState=%@ hasAccess=%@", String(describing: model.authState), String(model.hasAccess))
            }
        }
        #endif
        .onChange(of: scenePhase) { phase in
            model.scenePhaseChanged(phase)
        }
        .alert(
            Text("Something went wrong"),
            isPresented: Binding(
                get: { model.errorMessage != nil },
                set: { if !$0 { model.errorMessage = nil } }
            )
        ) {
            Button(role: .cancel) {} label: { Text("OK") }
        } message: {
            Text(verbatim: model.errorMessage ?? "")
        }
    }
}
