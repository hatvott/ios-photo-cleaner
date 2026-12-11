import SwiftUI

/// Cài đặt: mua/khôi phục, ngưỡng phát hiện, quyền riêng tư, xóa chỉ mục, phiên bản.
struct SettingsView: View {
    @EnvironmentObject private var model: AppViewModel
    @EnvironmentObject private var store: StoreService
    @EnvironmentObject private var quota: DeletionQuota
    @State private var showPaywall = false
    @State private var confirmReset = false

    var body: some View {
        Form {
            purchaseSection
            detectionSection
            ReminderSection()
            privacySection
            dataSection
            #if DEBUG
            DebugMeasureSection()
            #endif
            aboutSection
        }
        .navigationTitle(Text("Settings"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showPaywall) { PaywallView() }
        // Lỗi khôi phục/mua phát sinh ở màn này (Paywall có hộp thoại riêng, nên không hiện đôi khi đang mở Paywall).
        .alert(
            Text("Something went wrong"),
            isPresented: Binding(
                get: { store.lastError != nil && !showPaywall },
                set: { if !$0 { store.clearError() } }
            )
        ) {
            Button(role: .cancel) {} label: { Text("OK") }
        } message: {
            Text(verbatim: store.lastError ?? "")
        }
        .confirmationDialog(
            Text("Clear the index and scan again?"),
            isPresented: $confirmReset,
            titleVisibility: .visible
        ) {
            Button(role: .destructive) {
                model.resetIndex()
            } label: {
                Text("Clear index")
            }
            Button(role: .cancel) {} label: { Text("Cancel") }
        } message: {
            Text("This only clears the app's own analysis data. Your photos are not touched. The next scan starts from the beginning.")
        }
    }

    // MARK: - Mua

    private var purchaseSection: some View {
        Section {
            if store.isUnlocked {
                Label {
                    Text("Unlocked. Thank you for your support!")
                } icon: {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(.green)
                }
            } else {
                LabeledContent {
                    Text("\(quota.usedToday) / \(quota.dailyLimit)")
                } label: {
                    Text("Deleted today (free plan)")
                }
                Button {
                    showPaywall = true
                } label: {
                    Text("Unlock unlimited cleanup")
                }
            }
            Button {
                Task { await store.restore() }
            } label: {
                if store.isRestoring {
                    HStack(spacing: 8) { ProgressView(); Text("Restoring…") }
                } else {
                    Text("Restore purchase")
                }
            }
            .disabled(store.isRestoring || store.isPurchasing)
        } header: {
            Text("Purchase")
        } footer: {
            Text("One-time purchase, no subscription, no ads.")
        }
    }

    // MARK: - Ngưỡng

    private var detectionSection: some View {
        Section {
            Picker(selection: Binding(
                get: { model.preferences.largeVideoMinMB },
                set: { model.setLargeVideoMinMB($0) }
            )) {
                ForEach(options(DetectionPreferences.largeVideoOptionsMB, including: model.preferences.largeVideoMinMB), id: \.self) { mb in
                    Text(Fmt.mebibytes(mb)).tag(mb)
                }
            } label: {
                Text("Large video size")
            }
            Picker(selection: Binding(
                get: { model.preferences.oldScreenshotDays },
                set: { model.setOldScreenshotDays($0) }
            )) {
                ForEach(options(DetectionPreferences.oldScreenshotOptionsDays, including: model.preferences.oldScreenshotDays), id: \.self) { days in
                    Text("\(days) days").tag(days)
                }
            } label: {
                Text("Old screenshot age")
            }
        } header: {
            Text("Detection")
        } footer: {
            Text("Changing these rebuilds the results and resets your selection to the suggested items. Videos smaller than 25 MB are never listed.")
        }
    }

    /// Danh sách lựa chọn có chứa giá trị đang dùng (phòng khi giá trị lưu nằm ngoài danh sách chuẩn).
    private func options(_ base: [Int], including current: Int) -> [Int] {
        base.contains(current) ? base : (base + [current]).sorted()
    }

    // MARK: - Quyền riêng tư

    private var privacySection: some View {
        Section {
            // Ẩn khi URL còn là placeholder example.com (xem StoreConfig).
            if StoreConfig.showPrivacyPolicyLink {
                Link(destination: StoreConfig.privacyPolicyURL) {
                    Label {
                        Text("Privacy Policy")
                    } icon: {
                        Image(systemName: "hand.raised")
                    }
                }
            }
            if StoreConfig.showTermsOfUseLink {
                Link(destination: StoreConfig.termsOfUseURL) {
                    Label {
                        Text("Terms of Use")
                    } icon: {
                        Image(systemName: "doc.text")
                    }
                }
            }
        } header: {
            Text("Privacy")
        } footer: {
            Text("Photos are analyzed on your device and never uploaded. The app has no ads and no tracking.")
        }
    }

    // MARK: - Dữ liệu

    private var dataSection: some View {
        Section {
            Button(role: .destructive) {
                confirmReset = true
            } label: {
                Text("Clear index and scan again")
            }
            .disabled(model.isScanning || model.isDetecting)
        } header: {
            Text("Data")
        } footer: {
            if model.isScanning || model.isDetecting {
                Text("Stop the scan first.")
            }
        }
    }

    // MARK: - Phiên bản

    private var aboutSection: some View {
        Section {
            LabeledContent {
                Text(versionText)
            } label: {
                Text("Version")
            }
        } header: {
            Text("About")
        }
    }

    private var versionText: String {
        let info = Bundle.main.infoDictionary
        let version = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(version) (\(build))"
    }
}
