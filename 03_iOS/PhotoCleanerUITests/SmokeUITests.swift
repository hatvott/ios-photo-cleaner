import XCTest

/// Chạy thử trên Simulator (ci/smoke_sim.sh), không chạy trong bước test thường (-skip-testing).
/// Lý do: trên Simulator iOS 26, `simctl privacy grant photos` và ghi thẳng TCC.db đều không làm
/// PHPhotoLibrary báo đã cấp quyền (run 47795932071, 47797473386). Cách chắc chắn: bấm qua màn chào
/// và hộp thoại xin quyền của hệ thống như người dùng thật, rồi để app quét bộ ảnh tổng hợp đã nạp sẵn.
/// Ảnh chụp màn hình ghi vào thư mục SMOKE_OUT (truyền qua TEST_RUNNER_SMOKE_OUT).
final class SmokeUITests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    func testGrantPhotosAndScan() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-smokeAutoScan"]
        app.launch()
        shot("01_man_chao")

        // Màn giới thiệu: bấm Continue tới trang xin quyền.
        for _ in 0..<3 {
            let cont = app.buttons["Continue"]
            guard cont.waitForExistence(timeout: 5) else { break }
            cont.tap()
        }
        let allow = app.buttons["Allow photo access"]
        if allow.waitForExistence(timeout: 10) {
            allow.tap()
        } else {
            log("khong thay nut Allow photo access")
        }

        // Hộp thoại hệ thống: tên nút khác nhau theo phiên bản iOS; có bản hỏi xác nhận lần 2.
        var tapped = 0
        for _ in 0..<4 {
            guard let button = systemAllowButton(timeout: 8) else { break }
            log("bam nut he thong: \(button.label)")
            button.tap()
            tapped += 1
        }
        log("so lan bam hop thoai he thong: \(tapped)")
        shot("02_sau_cap_quyen")

        // Cho app quét (DashboardView tự quét khi có -smokeAutoScan). Chụp mỗi phút, dừng khi hết "Grouping results…"
        // và không còn vòng quay, tối đa 9 phút (lần 3, run 47825901356: quét xong 861 ảnh nhưng sau 2 phút vẫn đang nhóm).
        let start = Date()
        sleep(10); shot("03_sau_10s")
        var minute = 1
        while Date().timeIntervalSince(start) < 540 {
            sleep(20)
            let busy = app.staticTexts["Grouping results…"].exists || app.activityIndicators.count > 0
            if !busy {
                log("het dang xu ly sau \(Int(Date().timeIntervalSince(start)))s")
                break
            }
            if Date().timeIntervalSince(start) >= Double(minute * 60) {
                shot(String(format: "04_phut_%02d", minute)); minute += 1
            }
        }
        sleep(3); shot("05_cuoi")
        log("thoi_gian_cho=\(Int(Date().timeIntervalSince(start)))s")
        log("cay giao dien cuoi:\n\(app.debugDescription.prefix(4000))")

        XCTAssertFalse(app.buttons["Allow photo access"].exists, "Van o trang xin quyen anh")
    }

    /// Tìm nút cấp quyền đầy đủ trên hộp thoại hệ thống (springboard hoặc ngay trong tiến trình app).
    private func systemAllowButton(timeout: TimeInterval) -> XCUIElement? {
        let labels = ["Allow Full Access", "Allow Access to All Photos", "Allow All Photos", "Allow", "OK"]
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            for source in [springboard, XCUIApplication()] {
                for label in labels {
                    let b = source.buttons[label]
                    if b.exists && b.isHittable { return b }
                }
            }
            Thread.sleep(forTimeInterval: 0.5)
        }
        let alerts = springboard.alerts.allElementsBoundByIndex.map { $0.debugDescription.prefix(1500) }
        if !alerts.isEmpty { log("hop thoai con lai:\n\(alerts.joined(separator: "\n"))") }
        return nil
    }

    private var outDir: URL? {
        ProcessInfo.processInfo.environment["SMOKE_OUT"].map { URL(fileURLWithPath: $0) }
    }

    private func shot(_ name: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        let att = XCTAttachment(data: png, uniformTypeIdentifier: "public.png")
        att.name = name
        att.lifetime = .keepAlways
        add(att)
        if let dir = outDir { try? png.write(to: dir.appendingPathComponent("\(name).png")) }
    }

    private func log(_ line: String) {
        NSLog("SMOKE_UI %@", line)
        guard let dir = outDir else { return }
        let url = dir.appendingPathComponent("ui_test.txt")
        let data = Data((line + "\n").utf8)
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(data); try? h.close()
        } else {
            try? data.write(to: url)
        }
    }
}
