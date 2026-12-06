import XCTest
@testable import PhotoCleaner

final class IndexStoreTests: XCTestCase {
    private var path = ""

    override func setUpWithError() throws {
        path = FileManager.default.temporaryDirectory
            .appendingPathComponent("index-\(UUID().uuidString).sqlite").path
    }

    override func tearDownWithError() throws {
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(atPath: path + suffix)
        }
    }

    private func meta(_ id: String, modified: TimeInterval = 100) -> AssetMeta {
        AssetMeta(
            localIdentifier: id,
            creationDate: Date(timeIntervalSince1970: 50),
            modificationDate: Date(timeIntervalSince1970: modified),
            pixelWidth: 4000, pixelHeight: 3000,
            isScreenshot: false, burstId: nil
        )
    }

    func testSyncPendingSaveAndCounts() throws {
        let store = try IndexStore(path: path)
        try store.syncMetadata([meta("a"), meta("b"), meta("c")], removeMissing: true)
        XCTAssertEqual(try store.pendingIds(algoVersion: 1, limit: 10).count, 3)

        try store.saveBatch(
            analyses: [
                AnalysisRecord(id: "a", phash: UInt64.max, blurScore: 10, contrast: 20),
                AnalysisRecord(id: "b", phash: 1, blurScore: 11, contrast: 21)
            ],
            unavailable: ["c"],
            algoVersion: 1
        )
        XCTAssertEqual(try store.pendingIds(algoVersion: 1, limit: 10).count, 0)
        XCTAssertEqual(try store.counts(algoVersion: 1), IndexCounts(total: 3, analyzed: 2, unavailable: 1))

        // UInt64 đi qua Int64 phải trả lại đúng bit pattern.
        let rows = try store.fetchIndexed(algoVersion: 1)
        XCTAssertEqual(rows.first { $0.id == "a" }?.phash, UInt64.max)
    }

    func testModifiedAssetIsReanalyzedAndMissingIsRemoved() throws {
        let store = try IndexStore(path: path)
        try store.syncMetadata([meta("a"), meta("b")], removeMissing: true)
        try store.saveBatch(
            analyses: [
                AnalysisRecord(id: "a", phash: 1, blurScore: 1, contrast: 1),
                AnalysisRecord(id: "b", phash: 2, blurScore: 2, contrast: 2)
            ],
            unavailable: [], algoVersion: 1
        )
        // a bị sửa, b không còn.
        try store.syncMetadata([meta("a", modified: 999)], removeMissing: true)
        XCTAssertEqual(try store.pendingIds(algoVersion: 1, limit: 10), ["a"])
        XCTAssertEqual(try store.counts(algoVersion: 1).total, 1)
    }

    func testAlgoVersionChangeMakesAssetsPending() throws {
        let store = try IndexStore(path: path)
        try store.syncMetadata([meta("a")], removeMissing: true)
        try store.saveBatch(
            analyses: [AnalysisRecord(id: "a", phash: 1, blurScore: 1, contrast: 1)],
            unavailable: [], algoVersion: 1
        )
        XCTAssertEqual(try store.pendingIds(algoVersion: 2, limit: 10), ["a"])
    }

    func testChangeTokenRoundTrip() throws {
        let store = try IndexStore(path: path)
        XCTAssertNil(try store.changeToken())
        try store.saveChangeToken(Data([1, 2, 3]))
        XCTAssertEqual(try store.changeToken(), Data([1, 2, 3]))
    }
}
