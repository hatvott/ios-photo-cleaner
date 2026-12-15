import XCTest
@testable import PhotoCleaner

final class RecentlyDeletedTrackerTests: XCTestCase {
    private let day: TimeInterval = 86_400
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testSumsAndExpiresAfter30Days() {
        var t = RecentlyDeletedTracker()
        t.record(bytes: 100, free: 1000, now: t0)
        t.record(bytes: 50, free: 1100, now: t0.addingTimeInterval(10 * day))
        XCTAssertEqual(t.pendingBytes, 150)
        t.refresh(freeNow: 1100, now: t0.addingTimeInterval(31 * day))
        XCTAssertEqual(t.pendingBytes, 50)
        t.refresh(freeNow: 1100, now: t0.addingTimeInterval(41 * day))
        XCTAssertEqual(t.pendingBytes, 0)
        XCTAssertNil(t.freeAfterLastDeletion)
    }

    func testFreeSpaceRisingClearsEstimate() {
        var t = RecentlyDeletedTracker()
        t.record(bytes: 1000, free: 5000, now: t0)
        t.refresh(freeNow: 5300, now: t0.addingTimeInterval(day)) // tăng 300 < 800: giữ
        XCTAssertEqual(t.pendingBytes, 1000)
        t.refresh(freeNow: 5900, now: t0.addingTimeInterval(2 * day)) // tăng 900 >= 800: coi như đã làm trống
        XCTAssertEqual(t.pendingBytes, 0)
    }

    func testClearAndZeroBytesIgnored() {
        var t = RecentlyDeletedTracker()
        t.record(bytes: 0, free: 1, now: t0)
        XCTAssertTrue(t.entries.isEmpty)
        t.record(bytes: 10, free: 1, now: t0)
        t.clear()
        XCTAssertEqual(t.pendingBytes, 0)
    }
}
