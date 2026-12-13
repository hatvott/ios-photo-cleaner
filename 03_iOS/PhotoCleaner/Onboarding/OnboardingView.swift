import SwiftUI
import UIKit

/// Giới thiệu 3 trang (2 trang giá trị + 1 trang xin quyền). Hiện khi app chưa có quyền ảnh:
/// lần đầu (chưa chọn), đã từ chối, hoặc bị hạn chế (Screen Time/MDM).
/// Người đã xem phần giới thiệu thì vào thẳng trang quyền.
struct OnboardingView: View {
    @EnvironmentObject private var model: AppViewModel
    @AppStorage("onboarding.introSeen") private var introSeen = false
    @State private var page: Int

    private let lastPage = 2

    init() {
        let seen = UserDefaults.standard.bool(forKey: "onboarding.introSeen")
        _page = State(initialValue: seen ? 2 : 0)
    }

    var body: some View {
        VStack(spacing: 0) {
            TabView(selection: $page) {
                IntroPage(
                    symbol: "sparkles.rectangle.stack",
                    title: Text("Free up space on your iPhone"),
                    message: Text("Find duplicate photos, similar shots, blurry photos, screenshots and large videos in one place.")
                ).tag(0)
                IntroPage(
                    symbol: "lock.shield",
                    title: Text("Private by design"),
                    message: Text("Your photos are analyzed on your device and never uploaded. You review everything and choose what to delete.")
                ).tag(1)
                permissionPage.tag(2)
            }
            .tabViewStyle(.page(indexDisplayMode: .always))
            .indexViewStyle(.page(backgroundDisplayMode: .interactive))

            if page < lastPage {
                Button {
                    withAnimation { page += 1 }
                } label: {
                    Text("Continue").frame(maxWidth: .infinity, minHeight: 28)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .padding(.horizontal, 24)
                .padding(.bottom, 24)
            }
        }
        .background(Color(.systemBackground))
        .onChange(of: page) { newPage in
            if newPage == lastPage { introSeen = true }
        }
    }

    // MARK: - Trang xin quyền

    private var permissionPage: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: "photo.on.rectangle.angled")
                    .font(.system(size: 56))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text("Allow access to your photos")
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                Text("The app needs your permission to find duplicate and blurry photos and to delete the ones you choose. Choose Full Access for the best results.")
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)

                switch model.authState {
                case .denied:
                    deniedContent
                case .restricted:
                    restrictedContent
                default:
                    Button {
                        Task {
                            // Không có phản hồi nào từ hộp thoại hệ thống (trạng thái không đổi) thì mở Cài đặt, tránh nút "câm".
                            let ok = await model.requestPermission()
                            if !ok { openSystemSettings() }
                        }
                    } label: {
                        Text("Allow photo access").frame(maxWidth: .infinity, minHeight: 28)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    Button {
                        openSystemSettings()
                    } label: {
                        Text("Open Settings")
                    }
                    .buttonStyle(.borderless)
                    Button {
                        model.skipOnboarding()
                    } label: {
                        Text("Skip for now")
                    }
                    .buttonStyle(.borderless)
                    if let d = model.authDiagnostic {
                        Text(verbatim: d).font(.caption2.monospaced()).foregroundStyle(.secondary)
                    }
                    Text("If you choose Select Photos, the app only sees those photos and results will be incomplete. You can add more photos later.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(24)
            .padding(.bottom, 40) // chừa chỗ cho chấm trang
            .frame(maxWidth: .infinity)
        }
    }

    private var deniedContent: some View {
        VStack(spacing: 12) {
            Label {
                Text("Photo access is turned off. Turn it on in Settings, under Photos.")
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
            .font(.callout)
            Button {
                openSystemSettings()
            } label: {
                Text("Open Settings").frame(maxWidth: .infinity, minHeight: 28)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            Button {
                model.skipOnboarding()
            } label: {
                Text("Skip for now")
            }
            .buttonStyle(.borderless)
        }
    }

    private var restrictedContent: some View {
        Label {
            Text("Photo access is restricted on this device, for example by Screen Time or a device profile. The app cannot change this.")
        } icon: {
            Image(systemName: "hand.raised.fill").foregroundStyle(.orange)
        }
        .font(.callout)
    }

    private func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            UIApplication.shared.open(url)
        }
    }
}

struct IntroPage: View {
    let symbol: String
    let title: Text
    let message: Text

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Image(systemName: symbol)
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                    .padding(.top, 48)
                    .accessibilityHidden(true)
                title
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                message
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .padding(.bottom, 40)
            .frame(maxWidth: .infinity)
        }
    }
}
