import XCTest
@testable import PhotoCleaner

final class ScanMetricsTests: XCTestCase {
    func testAccumulatesPersistsAndResets() throws {
        let suite = "ScanMetricsTests"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let metrics = ScanMetrics(defaults: defaults)
        metrics.addBatch(photos: 16, inCloud: 3, seconds: 2)
        metrics.addBatch(photos: 8, inCloud: 1, seconds: 1)
        metrics.addTimeout()

        let reloaded = ScanMetrics(defaults: defaults).values
        XCTAssertEqual(reloaded.photos, 24)
        XCTAssertEqual(reloaded.inCloud, 4)
        XCTAssertEqual(reloaded.timeouts, 1)
        XCTAssertEqual(reloaded.photosPerSecond, 8, accuracy: 0.001)

        metrics.reset()
        XCTAssertEqual(metrics.values, ScanMetrics.Values())
    }
}
