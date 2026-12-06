import Foundation
import BackgroundTasks
import os

/// Quét nền chỉ để quét bù ảnh mới khi app đóng. Không thay lần quét đầu (lần đầu chạy foreground).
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

    /// Gọi khi app xuống nền và sau mỗi lần chạy nền.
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

    private static func handle(_ task: BGProcessingTask, coordinator: ScanCoordinator) {
        schedule()
        let work = Task {
            let result = await coordinator.run(mode: .incrementalOnly) { _ in }
            task.setTaskCompleted(success: result.phase == .finished || result.phase == .skipped)
        }
        // Hết thời gian: hủy Task, run() dừng sau lô hiện tại, phần đã ghi được giữ lại.
        task.expirationHandler = {
            work.cancel()
        }
    }
}
