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
        app.launchArguments = ["-smokeAutoScan", "-smokePremium"]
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

        // Hướng dẫn nhanh lần đầu (app mới cài): chụp rồi bỏ qua, nếu không nó che màn quét.
        let skip = app.buttons["guide.skip"]
        if skip.waitForExistence(timeout: 10) {
            shot("02_huong_dan")
            skip.tap()
        } else {
            XCTFail("Khong thay huong dan lan dau")
        }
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

    /// Bản Release không có -smokeAutoScan: bấm cấp quyền, bấm nút quét như người dùng thật, chờ nhóm xong, kiểm có kết quả.
    func testReleaseScan() throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launch()
        for _ in 0..<3 {
            let cont = app.buttons["Continue"]
            guard cont.waitForExistence(timeout: 5) else { break }
            cont.tap()
        }
        let allow = app.buttons["Allow photo access"]
        if allow.waitForExistence(timeout: 10) { allow.tap() }
        for _ in 0..<4 {
            guard let button = systemAllowButton(timeout: 8) else { break }
            button.tap()
        }
        let skip = app.buttons["guide.skip"]
        if skip.waitForExistence(timeout: 10) { skip.tap() }
        let scan = app.buttons["dash.scan"]
        XCTAssertTrue(scan.waitForExistence(timeout: 15), "Khong thay nut quet")
        shot("R01_truoc_quet")
        scan.tap()
        let start = Date()
        var done = false
        while Date().timeIntervalSince(start) < 540 {
            sleep(15)
            if app.buttons["dash.review"].exists && app.activityIndicators.count == 0 && app.progressIndicators.count == 0 {
                done = true; break
            }
        }
        shot("R02_sau_quet")
        log("release_quet_xong=\(done) sau \(Int(Date().timeIntervalSince(start)))s")
        XCTAssertTrue(done, "Ban Release khong ra ket qua sau 9 phut")
    }

    // MARK: - Chụp màn hình giao diện (ci/shots.sh, chạy sau testGrantPhotosAndScan trên cùng máy ảo)

    private func launchVietnamese() -> XCUIApplication {
        let app = XCUIApplication()
        let lang = ProcessInfo.processInfo.environment["SHOT_LANG"] ?? "vi"
        let locale = lang == "en" ? "en_US" : "vi_VN"
        app.launchArguments = ["-smokeAutoScan", "-smokePremium", "-AppleLanguages", "(\(lang))", "-AppleLocale", locale,
                               "-onboarding.introSeen", "YES", "-guide.seen", "YES"]
        app.launch()
        return app
    }

    /// Chờ quét và nhóm xong: có nút xem trước và không còn vòng quay.
    private func waitForResults(_ app: XCUIApplication) -> Bool {
        guard app.buttons["dash.review"].waitForExistence(timeout: 240) else { return false }
        let deadline = Date().addingTimeInterval(240)
        while Date() < deadline {
            sleep(5)
            if app.activityIndicators.count == 0 && app.progressIndicators.count == 0 { return true }
        }
        return false
    }

    private var prefix: String { ProcessInfo.processInfo.environment["SHOT_PREFIX"] ?? "shot" }

    func testScreenshots() throws {
        continueAfterFailure = true
        let app = launchVietnamese()
        XCTAssertTrue(waitForResults(app), "Khong thay ket qua quet")
        shot("\(prefix)_1_man_chinh")
        app.swipeUp()
        sleep(2)
        shot("\(prefix)_2_man_chinh_cuon")

        let category = app.buttons.matching(identifier: "dash.category").firstMatch
        if category.waitForExistence(timeout: 5) {
            category.tap()
            sleep(3)
            shot("\(prefix)_3_danh_sach_nhom")
            app.navigationBars.buttons.firstMatch.tap()
            sleep(2)
        } else {
            XCTFail("Khong co the loai nao")
        }

        app.swipeDown()
        sleep(2)
        app.buttons["dash.review"].tap()
        sleep(3)
        shot("\(prefix)_4_xem_truoc_xoa")
    }

    /// Chế độ vuốt (đánh dấu, hoàn tác) và phát video; cần máy ảo có video lớn (ci/shots.sh nạp).
    func testSwipeAndVideo() throws {
        continueAfterFailure = false
        let app = launchVietnamese()
        XCTAssertTrue(waitForResults(app), "Khong thay ket qua quet")

        let category = app.buttons.matching(identifier: "dash.category").firstMatch
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        category.tap()
        let swipe = app.buttons["category.swipe"]
        XCTAssertTrue(swipe.waitForExistence(timeout: 10), "Khong co nut che do vuot")
        swipe.tap()
        let mark = app.buttons["swipe.delete"]
        XCTAssertTrue(mark.waitForExistence(timeout: 10))
        mark.tap()
        sleep(3)
        shot("\(prefix)_7_che_do_vuot")
        app.buttons["swipe.undo"].tap()
        sleep(1)
        XCTAssertFalse(app.buttons["swipe.undo"].isEnabled, "Hoan tac xong van con buoc")
        app.navigationBars.buttons.firstMatch.tap()
        sleep(1)
        app.navigationBars.buttons.firstMatch.tap()
        sleep(2)

        let videos = app.buttons.matching(identifier: "dash.category")
            .matching(NSPredicate(format: "label CONTAINS %@", "Video lớn")).firstMatch
        for _ in 0..<4 where !(videos.exists && videos.isHittable) { app.swipeUp() }
        XCTAssertTrue(videos.exists, "Khong co loai video lon")
        videos.tap()
        let play = app.buttons["cell.play"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 10), "Khong co nut phat")
        shot("\(prefix)_8_danh_sach_video")
        play.tap()
        XCTAssertTrue(app.descendants(matching: .any)["video.player"].waitForExistence(timeout: 15), "Khong thay trinh phat")
        sleep(2)
        shot("\(prefix)_9_phat_video")
        app.buttons["video.close"].tap()
    }

    /// Xóa thật trên máy ảo (ảnh tổng hợp) để chụp màn chúc mừng.
    func testDeleteShowsSuccess() throws {
        continueAfterFailure = false
        let app = launchVietnamese()
        XCTAssertTrue(waitForResults(app), "Khong thay ket qua quet")
        app.buttons["dash.review"].tap()
        let delete = app.buttons["preview.delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        delete.tap()

        // Hộp xác nhận của app: "Xóa", hoặc khi vượt hạn mức ngày thì "Xóa N mục lớn nhất".
        let confirm = app.buttons.matching(NSPredicate(format: "label == %@ OR label == %@ OR label ENDSWITH %@ OR label ENDSWITH %@", "Xóa", "Delete", "lớn nhất", "largest")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "Khong thay hop xac nhan")
        shot("\(prefix)_5_xac_nhan_xoa")
        confirm.tap()

        // Hộp thoại xóa của hệ thống.
        let done = app.buttons["success.done"]
        let deadline = Date().addingTimeInterval(40)
        while Date() < deadline && !done.exists {
            for label in ["Delete", "Xóa"] {
                let b = springboard.buttons[label]
                if b.exists && b.isHittable { b.tap(); break }
            }
            Thread.sleep(forTimeInterval: 1)
        }
        if !done.waitForExistence(timeout: 10) {
            shot("\(prefix)_6_loi_khong_thay_man_chuc_mung")
            log("cay giao dien:\n\(springboard.debugDescription.prefix(2000))\n\(app.debugDescription.prefix(3000))")
            XCTFail("Khong thay man chuc mung")
            return
        }
        sleep(3)
        shot("\(prefix)_6_man_chuc_mung")

        // Mở lại app: lịch sử phải còn; rồi chụp màn lịch sử và phần nhắc dọn, sáng và tối.
        app.terminate()
        shotHistoryAndReminder(suffix: "sang")
        XCUIDevice.shared.appearance = .dark
        shotHistoryAndReminder(suffix: "toi")
        XCUIDevice.shared.appearance = .light
    }

    private func shotHistoryAndReminder(suffix: String) {
        let app = launchVietnamese()
        let history = app.buttons["dash.history"]
        XCTAssertTrue(history.waitForExistence(timeout: 30), "Khong co nut lich su")
        history.tap()
        XCTAssertTrue(app.staticTexts["history.total"].waitForExistence(timeout: 10), "Lich su trong sau khi xoa")
        sleep(2)
        shot("\(prefix)_10_lich_su_\(suffix)")
        app.navigationBars.buttons.firstMatch.tap()
        let settings = app.buttons["dash.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.tap()
        let reminder = app.switches["settings.reminder"]
        for _ in 0..<4 where !(reminder.exists && reminder.isHittable) { app.swipeUp() }
        XCTAssertTrue(reminder.waitForExistence(timeout: 5), "Khong co cong tac nhac don")
        XCTAssertEqual(reminder.value as? String, "0", "Nhac don phai mac dinh tat")
        sleep(1)
        shot("\(prefix)_11_nhac_don_\(suffix)")

        let guide = app.buttons["settings.guide"]
        for _ in 0..<4 where !(guide.exists && guide.isHittable) { app.swipeUp() }
        XCTAssertTrue(guide.waitForExistence(timeout: 5), "Khong co muc huong dan")
        sleep(1)
        shot("\(prefix)_12_gioi_thieu_\(suffix)")
        guide.tap()
        let skip = app.buttons["guide.skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10), "Khong mo duoc huong dan")
        sleep(1)
        shot("\(prefix)_13_huong_dan_\(suffix)")
        skip.tap()
        app.terminate()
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
