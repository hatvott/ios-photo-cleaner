import SwiftUI
import UIKit
import UserNotifications

/// Nhắc dọn cuối tuần bằng thông báo cục bộ (10:00 thứ Bảy). Mặc định tắt; chỉ xin quyền khi người dùng bật.
struct ReminderSection: View {
    @AppStorage("prefs.weekendReminder") private var enabled = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var store: StoreService
    @State private var showPaywall = false
    @State private var showDenied = false
    @State private var errorText: String?

    private static let requestId = "weekend-cleanup"

    var body: some View {
        Section {
            Toggle(isOn: Binding(get: { enabled }, set: { if store.isUnlocked || !$0 { setEnabled($0) } else { showPaywall = true } })) {
                Text("Weekend cleanup reminder")
            }
            .accessibilityIdentifier("settings.reminder")
            .sheet(isPresented: $showPaywall) { PaywallView() }
            .task { await syncWithSystem() }
            // Người dùng có thể tắt thông báo trong Cài đặt iOS rồi quay lại.
            .onChange(of: scenePhase) { phase in
                if phase == .active { Task { await syncWithSystem() } }
            }
            .alert(Text("Notifications are turned off"), isPresented: $showDenied) {
                Button {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                } label: {
                    Text("Open Settings")
                }
                Button(role: .cancel) {} label: { Text("Cancel") }
            } message: {
                Text("Allow notifications for this app in iOS Settings, then turn the reminder on again.")
            }
            .alert(
                Text("Something went wrong"),
                isPresented: Binding(get: { errorText != nil }, set: { if !$0 { errorText = nil } })
            ) {
                Button(role: .cancel) {} label: { Text("OK") }
            } message: {
                Text(verbatim: errorText ?? "")
            }
        } header: {
            Text("Reminder")
        } footer: {
            Text("A notification every Saturday at 10:00. Off by default.")
        }
    }

    private func setEnabled(_ on: Bool) {
        enabled = on
        guard on else {
            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.requestId])
            return
        }
        Task { @MainActor in
            do {
                try await schedule()
            } catch {
                enabled = false
                errorText = error.localizedDescription
            }
        }
    }

    @MainActor
    private func schedule() async throws {
        let center = UNUserNotificationCenter.current()
        // Đã từ chối trước đó thì trả false ngay, không hiện hộp thoại.
        let granted: Bool
        do {
            granted = try await center.requestAuthorization(options: [.alert, .sound])
        } catch let error as UNError where error.code == .notificationsNotAllowed {
            granted = false
        }
        guard granted else {
            enabled = false
            showDenied = true
            return
        }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Time to clean up")
        content.body = String(localized: "Take a few minutes to clear duplicate and blurry photos.")
        content.sound = .default
        var when = DateComponents()
        when.calendar = Calendar(identifier: .gregorian)
        when.weekday = 7
        when.hour = 10
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: true)
        try await center.add(UNNotificationRequest(identifier: Self.requestId, content: content, trigger: trigger))
        // Người dùng đã tắt lại trong lúc chờ.
        if !enabled { center.removePendingNotificationRequests(withIdentifiers: [Self.requestId]) }
    }

    @MainActor
    private func syncWithSystem() async {
        guard enabled else { return }
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        if status == .denied || status == .notDetermined {
            setEnabled(false)
        }
    }
}
