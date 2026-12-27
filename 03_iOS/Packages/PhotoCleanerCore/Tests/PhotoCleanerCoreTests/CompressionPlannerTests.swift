import XCTest
@testable import PhotoCleanerCore

final class CompressionPlannerTests: XCTestCase {
    private let mb: Int64 = 1_048_576

    func testIneligibleSmallOrCloud() {
        XCTAssertFalse(CompressionPlanner.isEligible(.init(id: "a", kind: .video, byteSize: 10 * mb, isLocal: true)))
        XCTAssertFalse(CompressionPlanner.isEligible(.init(id: "b", kind: .photo, byteSize: 7 * mb, isLocal: true)))
        XCTAssertFalse(CompressionPlanner.isEligible(.init(id: "c", kind: .video, byteSize: 900 * mb, isLocal: false)))
    }

    func testEligibleThresholds() {
        XCTAssertTrue(CompressionPlanner.isEligible(.init(id: "a", kind: .video, byteSize: 20 * mb, isLocal: true)))
        XCTAssertTrue(CompressionPlanner.isEligible(.init(id: "b", kind: .photo, byteSize: 8 * mb, isLocal: true)))
    }

    func testEstimateBalanced() {
        let e = CompressionPlanner.estimate(.init(id: "a", kind: .video, byteSize: 1000, isLocal: true))
        XCTAssertEqual(e.estimatedBytes, 550)
        XCTAssertEqual(e.savedBytes, 450)
    }

    func testPlanSortedBySavedAndTotal() {
        let p = CompressionPlanner.plan([
            .init(id: "small", kind: .video, byteSize: 100 * mb, isLocal: true),
            .init(id: "big", kind: .video, byteSize: 1000 * mb, isLocal: true),
            .init(id: "cloud", kind: .video, byteSize: 5000 * mb, isLocal: false),
            .init(id: "tiny", kind: .photo, byteSize: mb, isLocal: true),
        ])
        XCTAssertEqual(p.map(\.id), ["big", "small"])
        XCTAssertEqual(CompressionPlanner.totalSaved(p), p[0].savedBytes + p[1].savedBytes)
    }

    func testHighLevelSavesLess() {
        let c = CompressionCandidate(id: "a", kind: .video, byteSize: 1000, isLocal: true)
        XCTAssertLessThan(CompressionPlanner.estimate(c, level: .high).savedBytes,
                          CompressionPlanner.estimate(c, level: .balanced).savedBytes)
    }

    func testValidOutput() {
        XCTAssertTrue(CompressionPlanner.isValidOutput(originalDuration: 60, newDuration: 60.3, originalBytes: 100, newBytes: 60))
        XCTAssertFalse(CompressionPlanner.isValidOutput(originalDuration: 60, newDuration: 58, originalBytes: 100, newBytes: 60))
        XCTAssertFalse(CompressionPlanner.isValidOutput(originalDuration: 60, newDuration: 60, originalBytes: 100, newBytes: 100))
        XCTAssertFalse(CompressionPlanner.isValidOutput(originalDuration: 60, newDuration: 60, originalBytes: 100, newBytes: 0))
    }

    func testPhotoOutputValid() {
        XCTAssertTrue(CompressionPlanner.isValidPhotoOutput(originalBytes: 100, newBytes: 60))
        XCTAssertFalse(CompressionPlanner.isValidPhotoOutput(originalBytes: 100, newBytes: 100))
        XCTAssertFalse(CompressionPlanner.isValidPhotoOutput(originalBytes: 100, newBytes: 0))
    }
}
