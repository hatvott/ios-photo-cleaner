import Foundation
import BackgroundTasks
import os

/// Quét nền chỉ để quét bù ảnh mới (và ảnh còn dang dở của lần quét đầu) khi app đóng.
/// Lần quét đầu chạy khi app mở. Hệ thống quyết định có chạy hay không và khi nào: không có bảo đảm.
/// Apple không nêu giới hạn thời gian của BGProcessingTask: không giả định, mỗi lô đã lưu riêng.
/// TODO(Mac): thử bằng lệnh debugger `e -l objc -- (void)[[BGTaskScheduler sharedScheduler]
/// _simulateLaunchForTaskWithIdentifier:@"com.hatvott.photocleaner.refresh"]`; Simulator không chạy BGTask.
enum BackgroundScan {
    static let taskIdentifier = "com.hatvott.photocleaner.refresh"
    private static let log = Logger(subsystem: "com.hatvott.photocleaner", category: "background")

    /// Phải gọi trước khi app khởi chạy xong (trong init của App).
    /// TODO(Mac): kiểm đăng ký trong App.init là đủ sớm với vòng đời SwiftUI.
    static func register(coordinator: ScanCoordinator) {
        let registered = BGTaskScheduler.shared.register(forTaskWithIdentifier: taskIdentifier, using: nil) { task in
            guard let processing = task as? BGProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            handle(processing, coordinator: coordinator)
        }
        if !registered {
            log.error("Không đăng ký được BGTask: kiểm BGTaskSchedulerPermittedIdentifiers trong Info.plist")
        }
    }

    /// Gọi khi app xuống nền (và sau mỗi lần chạy nền). Gọi lại nhiều lần an toàn: cùng identifier thì thay yêu cầu cũ.
    /// Yêu cầu sạc: quét ảnh tốn pin. TODO(Mac): kiểm submit() có lỗi khi đã có yêu cầu cùng identifier không.
    static func schedule() {
        let request = BGProcessingTaskRequest(identifier: taskIdentifier)
        request.requiresExternalPower = true
        request.requiresNetworkConnectivity = false
        request.earliestBeginDate = Date(timeIntervalSinceNow: 6 * 3600)
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            // Simulator hoặc người dùng tắt Background App Refresh sẽ rơi vào đây.
            log.error("Không lên lịch được BGProcessingTask: \(error.localizedDescription)")
        }
    }

    /// Đảm bảo setTaskCompleted chỉ gọi 1 lần (hết giờ và xong việc có thể xảy ra gần nhau).
    private final class CompletionGate: @unchecked Sendable {
        private let lock = NSLock()
        private var done = false
        func complete(_ task: BGProcessingTask, success: Bool) {
            lock.lock()
            let first = !done
            done = true
            lock.unlock()
            if first { task.setTaskCompleted(success: success) }
        }
    }

    private static func handle(_ task: BGProcessingTask, coordinator: ScanCoordinator) {
        // Đặt lịch lần sau ngay từ đầu: nếu bị hệ thống dừng đột ngột vẫn còn lịch.
        schedule()
        let gate = CompletionGate()
        let work = Task {
            let result = await coordinator.run(mode: .incrementalOnly, retryUnavailable: false) { _ in }
            // Xong, bỏ qua (chưa có lần quét đầy đủ) hoặc lần khác đang chạy: không coi là lỗi.
            let okPhases: [ScanProgress.Phase] = [.finished, .skipped, .busy]
            let ok = okPhases.contains(result.phase)
            gate.complete(task, success: ok)
        }
        // Hết thời gian: hủy Task. run() ghi lô hiện tại rồi trả .cancelled; Task trên gọi setTaskCompleted(false).
        task.expirationHandler = {
            work.cancel()
        }
    }
}
