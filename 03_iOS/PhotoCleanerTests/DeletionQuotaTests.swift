import XCTest
@testable import PhotoCleaner

@MainActor
final class DeletionQuotaTests: XCTestCase {
    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Asia/Ho_Chi_Minh")!
        return c
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 12, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    /// Đồng hồ giả: đổi `current` để "sang ngày".
    private final class FakeClock {
        var current: Date
        init(_ d: Date) { current = d }
    }

    private func makeDefaults() -> UserDefaults {
        let suite = "DeletionQuotaTests-\(UUID().uuidString)"
        addTeardownBlock { UserDefaults.standard.removePersistentDomain(forName: suite) }
        return UserDefaults(suiteName: suite)!
    }

    private func makeQuota(
        defaults: UserDefaults? = nil, clock: FakeClock, limit: Int = 50, unlocked: Bool = false
    ) -> DeletionQuota {
        DeletionQuota(
            defaults: defaults ?? makeDefaults(), calendar: calendar,
            now: { clock.current }, dailyLimit: limit, isUnlocked: unlocked, enforcesLimit: true
        )
    }

    func testFreshStartHasFullQuota() {
        let q = makeQuota(clock: FakeClock(date(2026, 12, 6)))
        XCTAssertEqual(q.usedToday, 0)
        XCTAssertEqual(q.remainingToday, 50)
        XCTAssertTrue(q.canDelete(count: 50))
        XCTAssertFalse(q.canDelete(count: 51))
    }

    func testBoundaryAtExactlyLimit() {
        let q = makeQuota(clock: FakeClock(date(2026, 12, 6)))
        q.recordDeletion(count: 49)
        XCTAssertTrue(q.canDelete(count: 1))
        XCTAssertFalse(q.canDelete(count: 2))
        q.recordDeletion(count: 1)
        XCTAssertEqual(q.remainingToday, 0)
        XCTAssertFalse(q.canDelete(count: 1))
    }

    func testZeroOrNegativeCount() {
        let q = makeQuota(clock: FakeClock(date(2026, 12, 6)))
        q.recordDeletion(count: 50)
        XCTAssertTrue(q.canDelete(count: 0))
        q.recordDeletion(count: 0)
        q.recordDeletion(count: -5)
        XCTAssertEqual(q.usedToday, 50)
    }

    func testOverLimitRecordKeepsRemainingAtZero() {
        let q = makeQuota(clock: FakeClock(date(2026, 12, 6)))
        q.recordDeletion(count: 80)
        XCTAssertEqual(q.remainingToday, 0)
    }

    func testResetsAtLocalMidnight() {
        let clock = FakeClock(date(2026, 12, 6, 23, 59))
        let q = makeQuota(clock: clock)
        q.recordDeletion(count: 50)
        XCTAssertFalse(q.canDelete(count: 1))
        clock.current = date(2026, 12, 7, 0, 0)
        XCTAssertEqual(q.usedToday, 0)
        XCTAssertEqual(q.remainingToday, 50)
        XCTAssertTrue(q.canDelete(count: 50))
    }

    func testRecordOnNewDayStartsFromZero() {
        let clock = FakeClock(date(2026, 12, 6))
        let q = makeQuota(clock: clock)
        q.recordDeletion(count: 40)
        clock.current = date(2026, 12, 7)
        q.recordDeletion(count: 5)
        XCTAssertEqual(q.usedToday, 5)
    }

    func testUnlockedHasNoLimit() {
        let q = makeQuota(clock: FakeClock(date(2026, 12, 6)))
        q.recordDeletion(count: 50)
        XCTAssertFalse(q.canDelete(count: 1))
        q.isUnlocked = true
        XCTAssertNil(q.remainingToday)
        XCTAssertTrue(q.canDelete(count: 10_000))
        // Khóa lại (vd hoàn tiền): bộ đếm vẫn giữ.
        q.isUnlocked = false
        XCTAssertEqual(q.remainingToday, 0)
    }

    func testUnlockedStillRecords() {
        let q = makeQuota(clock: FakeClock(date(2026, 12, 6)), unlocked: true)
        q.recordDeletion(count: 70)
        XCTAssertEqual(q.usedToday, 70)
    }

    func testPersistsAcrossInstances() {
        let defaults = makeDefaults()
        let clock = FakeClock(date(2026, 12, 6))
        makeQuota(defaults: defaults, clock: clock).recordDeletion(count: 30)
        let again = makeQuota(defaults: defaults, clock: clock)
        XCTAssertEqual(again.usedToday, 30)
        XCTAssertEqual(again.remainingToday, 20)
    }

    /// Chỉnh giờ máy lùi sang ngày trước không được reset bộ đếm.
    func testClockSetBackKeepsCount() {
        let clock = FakeClock(date(2026, 12, 7, 10, 0))
        let q = makeQuota(clock: clock)
        q.recordDeletion(count: 50)
        clock.current = date(2026, 12, 6, 10, 0)
        XCTAssertEqual(q.usedToday, 50)
        XCTAssertFalse(q.canDelete(count: 1))
        // Ghi tiếp khi giờ đang lùi: cộng dồn, không về 0.
        q.recordDeletion(count: 3)
        XCTAssertEqual(q.usedToday, 53)
        // Giờ thật quay lại và qua mốc: sang kỳ mới.
        clock.current = date(2026, 12, 8, 0, 5)
        XCTAssertEqual(q.usedToday, 0)
    }

    /// Chỉnh lùi sang nửa đêm (23:50 hôm trước) vẫn giữ.
    func testClockSetBackAcrossMidnightKeepsCount() {
        let clock = FakeClock(date(2026, 12, 7, 0, 10))
        let q = makeQuota(clock: clock)
        q.recordDeletion(count: 20)
        clock.current = date(2026, 12, 6, 23, 50)
        XCTAssertEqual(q.usedToday, 20)
    }

    /// Chỉnh nhầm tiến xa rồi lùi lại: chỉ bị giữ tối đa 48 giờ, không khóa cả năm.
    func testClockFarFutureDoesNotLockForever() {
        let clock = FakeClock(date(2027, 12, 7))
        let q = makeQuota(clock: clock)
        q.recordDeletion(count: 50)
        clock.current = date(2026, 12, 7)
        XCTAssertEqual(q.usedToday, 0)
        XCTAssertTrue(q.canDelete(count: 50))
    }

    func testBackwardClockPersistsAcrossInstances() {
        let defaults = makeDefaults()
        let clock = FakeClock(date(2026, 12, 7, 10, 0))
        makeQuota(defaults: defaults, clock: clock).recordDeletion(count: 50)
        clock.current = date(2026, 12, 6, 10, 0)
        XCTAssertEqual(makeQuota(defaults: defaults, clock: clock).usedToday, 50)
    }

    /// Liên kết pháp lý chỉ hiện khi URL không còn là placeholder example.com.
    func testPlaceholderLegalURLDetection() {
        XCTAssertTrue(StoreConfig.isPlaceholder(URL(string: "https://example.com/TODO-privacy-policy")!))
        XCTAssertTrue(StoreConfig.isPlaceholder(URL(string: "https://www.example.com/x")!))
        XCTAssertFalse(StoreConfig.isPlaceholder(URL(string: "https://hatvott.github.io/privacy")!))
    }

    func testCustomLimit() {
        let q = makeQuota(clock: FakeClock(date(2026, 12, 6)), limit: 3)
        XCTAssertTrue(q.canDelete(count: 3))
        XCTAssertFalse(q.canDelete(count: 4))
    }
}

final class DeletionQuotaOffTests: XCTestCase {
    @MainActor
    func testLimitOffMeansUnlimited() {
        let q = DeletionQuota(defaults: UserDefaults(suiteName: "q.off.\(UUID().uuidString)")!, dailyLimit: 50, enforcesLimit: false)
        q.recordDeletion(count: 500)
        XCTAssertNil(q.remainingToday)
        XCTAssertTrue(q.canDelete(count: 1000))
    }
}
