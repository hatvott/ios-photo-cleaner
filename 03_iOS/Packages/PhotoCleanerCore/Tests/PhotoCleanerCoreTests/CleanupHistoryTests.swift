import XCTest
@testable import PhotoCleanerCore

final class CleanupHistoryTests: XCTestCase {
    private var url = URL(fileURLWithPath: "/")

    override func setUpWithError() throws {
        url = FileManager.default.temporaryDirectory
            .appendingPathComponent("history-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("history.json")
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    private func record(_ time: TimeInterval, items: Int, bytes: Int64, estimated: Bool = false) -> CleanupRecord {
        CleanupRecord(date: Date(timeIntervalSince1970: time), itemCount: items, freedBytes: bytes, isEstimated: estimated)
    }

    func testTotalsAndGroupingByDay() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(secondsFromGMT: 7 * 3600))
        // 16:00 và 18:00 UTC cùng ngày UTC nhưng khác ngày ở UTC+7.
        let history = CleanupHistory(records: [
            record(16 * 3600, items: 2, bytes: 100),
            record(18 * 3600, items: 3, bytes: 200, estimated: true),
            record(19 * 3600, items: 1, bytes: 50)
        ])
        XCTAssertEqual(history.totalItems, 6)
        XCTAssertEqual(history.totalBytes, 350)
        XCTAssertTrue(history.isEstimated)
        let days = history.days(calendar: calendar)
        XCTAssertEqual(days.map(\.itemCount), [4, 2])
        XCTAssertEqual(days.map(\.freedBytes), [250, 100])
        XCTAssertEqual(days.map(\.isEstimated), [true, false])
    }

    func testAppendPersistsAndSkipsEmptyDeletion() throws {
        XCTAssertEqual(try CleanupHistory.load(from: url), CleanupHistory())
        try CleanupHistory.append(record(10, items: 2, bytes: 100), at: url)
        try CleanupHistory.append(record(20, items: 0, bytes: 0), at: url)
        try CleanupHistory.append(record(30, items: 1, bytes: 5), at: url)
        let loaded = try CleanupHistory.load(from: url)
        XCTAssertEqual(loaded.records.count, 2)
        XCTAssertEqual(loaded.totalBytes, 105)
    }

    func testBrokenFileIsKeptAside() throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("hong".utf8).write(to: url)
        XCTAssertEqual(try CleanupHistory.load(from: url), CleanupHistory())
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.appendingPathExtension("bad").path))
    }
}
