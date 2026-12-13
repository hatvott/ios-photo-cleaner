import XCTest
import GRDB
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

    private func meta(
        _ id: String, modified: TimeInterval = 100, kind: MediaKind = .image,
        duration: Double? = nil, favorite: Bool = false
    ) -> AssetMeta {
        AssetMeta(
            localIdentifier: id, kind: kind,
            creationDate: Date(timeIntervalSince1970: 50),
            modificationDate: Date(timeIntervalSince1970: modified),
            pixelWidth: 4000, pixelHeight: 3000, duration: duration,
            isScreenshot: false, isFavorite: favorite, burstId: nil
        )
    }

    private func record(_ id: String, hash: UInt64 = 1) -> AnalysisRecord {
        AnalysisRecord(
            id: id, phash: hash, rotatedHashes: [hash &+ 1, hash &+ 2, UInt64.max], cropHash: hash &+ 3,
            blurScore: 10, contrast: 20
        )
    }

    // MARK: - Migration

    func testMigrationV2KeepsV1DataAndAddsDefaults() throws {
        // Dựng DB ở v1, ghi 1 dòng bằng schema cũ, rồi chạy migration đầy đủ.
        let pool = try DatabasePool(path: path)
        try IndexStore.makeMigrator().migrate(pool, upTo: IndexStore.migrationV1)
        try pool.write { db in
            try db.execute(sql: """
                INSERT INTO assets (localIdentifier, creationDate, pixelWidth, pixelHeight, phash, analyzedAt, algoVersion)
                VALUES ('old', 50, 10, 20, 7, 1, 1)
                """)
        }
        try IndexStore.makeMigrator().migrate(pool)
        try pool.read { db in
            let row = try XCTUnwrap(Row.fetchOne(db, sql: "SELECT * FROM assets WHERE localIdentifier = 'old'"))
            XCTAssertEqual(row["phash"] as Int64?, 7)
            XCTAssertEqual(row["mediaType"] as Int?, 0)
            XCTAssertEqual(row["isFavorite"] as Bool?, false)
            XCTAssertEqual(row["sizeExact"] as Bool?, false)
            XCTAssertNil(row["byteSize"] as Int64?)
            XCTAssertNil(row["phash90"] as Int64?)
            XCTAssertNotNil(try Row.fetchOne(db, sql: "SELECT fullListingAt, lastRunAt, lastRunResult FROM scan_state"))
        }
    }

    func testOpeningStoreTwiceIsIdempotent() throws {
        _ = try IndexStore(path: path)
        XCTAssertNoThrow(try IndexStore(path: path))
    }

    // MARK: - Đồng bộ, quét tiếp, độ phủ

    func testSyncPendingSaveAndCounts() throws {
        let store = try IndexStore(path: path)
        try store.syncMetadata([meta("a"), meta("b"), meta("c")], removeMissing: true)
        XCTAssertEqual(try store.pendingIds(algoVersion: 1, limit: 10).count, 3)

        try store.saveBatch(
            analyses: [record("a", hash: UInt64.max), record("b")],
            unavailable: [UnavailableAsset(id: "c", reason: .iCloud)],
            algoVersion: 1
        )
        XCTAssertEqual(try store.pendingIds(algoVersion: 1, limit: 10).count, 0)
        XCTAssertEqual(
            try store.counts(algoVersion: 1),
            IndexCounts(images: 3, analyzed: 2, inCloud: 1, unreadable: 0, videos: 0, videosSized: 0)
        )

        // UInt64 đi qua Int64 phải trả lại đúng bit pattern, kể cả hash xoay và hash viền cắt.
        let rows = try store.fetchIndexedImages(algoVersion: 1)
        let a = try XCTUnwrap(rows.first { $0.id == "a" })
        XCTAssertEqual(a.phash, UInt64.max)
        XCTAssertEqual(a.rotatedHashes, [UInt64.max &+ 1, UInt64.max &+ 2, UInt64.max])
        XCTAssertEqual(a.cropHash, UInt64.max &+ 3)
    }

    func testUnavailableSplitsICloudFromOtherAndClearsOnNewRun() throws {
        let store = try IndexStore(path: path)
        try store.syncMetadata([meta("a"), meta("b")], removeMissing: true)
        try store.saveBatch(
            analyses: [],
            unavailable: [UnavailableAsset(id: "a", reason: .iCloud), UnavailableAsset(id: "b", reason: .other)],
            algoVersion: 1
        )
        let c = try store.counts(algoVersion: 1)
        XCTAssertEqual(c.inCloud, 1)
        XCTAssertEqual(c.unreadable, 1)
        XCTAssertEqual(c.unavailable, 2)
        // Ảnh không đọc được không còn "chờ" trong lần chạy này.
        XCTAssertTrue(try store.pendingIds(algoVersion: 1, limit: 10).isEmpty)
        // Lần quét mới thử lại.
        try store.clearUnavailableFlags()
        XCTAssertEqual(try store.pendingIds(algoVersion: 1, limit: 10).count, 2)
        XCTAssertEqual(try store.counts(algoVersion: 1).unavailable, 0)
    }

    func testResumeAfterReopenDoesNotRescanAnalyzedAssets() throws {
        var store: IndexStore? = try IndexStore(path: path)
        try store?.syncMetadata([meta("a"), meta("b"), meta("c")], removeMissing: true)
        try store?.saveBatch(analyses: [record("a")], unavailable: [], algoVersion: 1)
        store = nil // mô phỏng app bị tắt
        let reopened = try IndexStore(path: path)
        XCTAssertEqual(Set(try reopened.pendingIds(algoVersion: 1, limit: 10)), ["b", "c"])
    }

    func testModifiedAssetIsReanalyzedAndMissingIsRemoved() throws {
        let store = try IndexStore(path: path)
        try store.syncMetadata([meta("a"), meta("b")], removeMissing: true)
        try store.saveBatch(analyses: [record("a"), record("b", hash: 2)], unavailable: [], algoVersion: 1)
        // a bị sửa, b không còn.
        try store.syncMetadata([meta("a", modified: 999)], removeMissing: true)
        XCTAssertEqual(try store.pendingIds(algoVersion: 1, limit: 10), ["a"])
        XCTAssertEqual(try store.counts(algoVersion: 1).images, 1)
        // Hash xoay cũ phải bị xóa cùng kết quả cũ.
        XCTAssertTrue(try store.fetchIndexedImages(algoVersion: 1).isEmpty)
    }

    func testQualityCacheValidUntilAssetModifiedOrVersionChanges() throws {
        let store = try IndexStore(path: path)
        try store.syncMetadata([meta("a"), meta("b")], removeMissing: true)
        try store.saveQuality([(id: "a", face: 0.8, eyes: 0.2), (id: "b", face: nil, eyes: nil)], version: 1)
        let hit = try store.cachedQuality(ids: ["a", "b", "c"], version: 1)
        XCTAssertEqual(hit["a"]?.face, 0.8)
        XCTAssertEqual(hit["a"]?.eyes, 0.2)
        XCTAssertNotNil(hit["b"], "đã chấm, không có mặt vẫn là cache hợp lệ")
        XCTAssertNil(hit["c"])
        XCTAssertTrue(try store.cachedQuality(ids: ["a"], version: 2).isEmpty)
        // a bị sửa thì cache của a hết hiệu lực, b giữ.
        try store.syncMetadata([meta("a", modified: 999), meta("b")], removeMissing: false)
        let after = try store.cachedQuality(ids: ["a", "b"], version: 1)
        XCTAssertNil(after["a"])
        XCTAssertNotNil(after["b"])
    }

    func testAlgoVersionChangeMakesAssetsPending() throws {
        let store = try IndexStore(path: path)
        try store.syncMetadata([meta("a")], removeMissing: true)
        try store.saveBatch(analyses: [record("a")], unavailable: [], algoVersion: 1)
        XCTAssertEqual(try store.pendingIds(algoVersion: 2, limit: 10), ["a"])
        XCTAssertEqual(try store.counts(algoVersion: 2).analyzed, 0)
    }

    // MARK: - Video, dung lượng

    func testVideosAreSeparateFromImagesAndSizesPersist() throws {
        let store = try IndexStore(path: path)
        try store.syncMetadata(
            [meta("img"), meta("vid", kind: .video, duration: 12.5, favorite: true)], removeMissing: true
        )
        // Video không nằm trong hàng đợi phân tích ảnh.
        XCTAssertEqual(try store.pendingIds(algoVersion: 1, limit: 10), ["img"])
        XCTAssertEqual(try store.videosNeedingSize(limit: 10).map { $0.id }, ["vid"])

        try store.saveSizes([SizeRecord(id: "vid", bytes: 123_456_789, isExact: true)])
        XCTAssertTrue(try store.videosNeedingSize(limit: 10).isEmpty)
        let c = try store.counts(algoVersion: 1)
        XCTAssertEqual(c.images, 1)
        XCTAssertEqual(c.videos, 1)
        XCTAssertEqual(c.videosSized, 1)

        let video = try XCTUnwrap(try store.fetchVideos().first)
        XCTAssertEqual(video.byteSize, 123_456_789)
        XCTAssertTrue(video.sizeIsExact)
        XCTAssertEqual(video.duration, 12.5)
        XCTAssertTrue(video.isFavorite)
    }

    func testModifiedVideoLosesSize() throws {
        let store = try IndexStore(path: path)
        try store.syncMetadata([meta("vid", kind: .video, duration: 5)], removeMissing: true)
        try store.saveSizes([SizeRecord(id: "vid", bytes: 10, isExact: false)])
        try store.syncMetadata([meta("vid", modified: 999, kind: .video, duration: 5)], removeMissing: false)
        XCTAssertEqual(try store.videosNeedingSize(limit: 10).count, 1)
    }

    // MARK: - Token, quét tăng dần

    func testChangeTokenRoundTrip() throws {
        let store = try IndexStore(path: path)
        XCTAssertNil(try store.changeToken())
        try store.saveChangeToken(Data([1, 2, 3]))
        XCTAssertEqual(try store.changeToken(), Data([1, 2, 3]))
        try store.invalidateChangeToken()
        XCTAssertNil(try store.changeToken())
    }

    func testFullListingIsAtomicWithTokenAndRecordsState() throws {
        let store = try IndexStore(path: path)
        XCTAssertFalse(try store.scanState().hasChangeToken)
        try store.applyFullListing([meta("a"), meta("b")], token: Data([9]))
        let state = try store.scanState()
        XCTAssertTrue(state.hasChangeToken)
        XCTAssertNotNil(state.fullListingAt)
        XCTAssertEqual(try store.counts(algoVersion: 1).images, 2)
    }

    func testApplyDeltaInsertsUpdatesDeletesAndKeepsOthers() throws {
        let store = try IndexStore(path: path)
        try store.applyFullListing([meta("a"), meta("b"), meta("c")], token: Data([1]))
        try store.saveBatch(analyses: [record("a"), record("b"), record("c")], unavailable: [], algoVersion: 1)
        try store.applyDelta(changed: [meta("b", modified: 500), meta("d")], deleted: ["c"], token: Data([2]))
        XCTAssertEqual(try store.changeToken(), Data([2]))
        XCTAssertEqual(Set(try store.pendingIds(algoVersion: 1, limit: 10)), ["b", "d"]) // b đổi, d mới
        XCTAssertEqual(try store.counts(algoVersion: 1).images, 3) // a, b, d
    }

    func testMarkRunFinishedIsReadable() throws {
        let store = try IndexStore(path: path)
        try store.markRunFinished(result: "cancelled")
        let state = try store.scanState()
        XCTAssertEqual(state.lastRunResult, "cancelled")
        XCTAssertNotNil(state.lastRunAt)
    }

    func testCountsOnEmptyStoreAreZero() throws {
        let store = try IndexStore(path: path)
        XCTAssertEqual(try store.counts(algoVersion: 1), IndexCounts())
    }

    func testResetAllClearsAssetsAndScanState() throws {
        let store = try IndexStore(path: path)
        try store.applyFullListing([meta("a"), meta("b")], token: Data([1]))
        try store.saveBatch(analyses: [record("a")], unavailable: [], algoVersion: 1)
        try store.markRunFinished(result: "finished")
        try store.resetAll()
        XCTAssertEqual(try store.counts(algoVersion: 1), IndexCounts())
        let state = try store.scanState()
        XCTAssertFalse(state.hasChangeToken)
        XCTAssertNil(state.fullListingAt)
        XCTAssertNil(state.lastRunResult)
        // Dùng lại được sau khi reset.
        try store.applyFullListing([meta("c")], token: Data([2]))
        XCTAssertEqual(try store.counts(algoVersion: 1).images, 1)
    }

    // MARK: - Phát hiện thay đổi, quyền, phục hồi tệp hỏng

    func testFullListingReportsWhetherIndexChanged() throws {
        let store = try IndexStore(path: path)
        XCTAssertTrue(try store.applyFullListing([meta("a"), meta("b")], token: Data([1]), auth: 3))
        // Liệt kê lại y hệt: không đổi gì, không cần dựng lại kết quả.
        XCTAssertFalse(try store.applyFullListing([meta("a"), meta("b")], token: Data([2]), auth: 3))
        // Ảnh bị xóa ngoài app.
        XCTAssertTrue(try store.applyFullListing([meta("a")], token: Data([3]), auth: 3))
        // Ảnh được đặt yêu thích (modificationDate giữ nguyên) vẫn là thay đổi.
        XCTAssertTrue(try store.applyFullListing([meta("a", favorite: true)], token: Data([4]), auth: 3))
        // Ảnh được sửa.
        XCTAssertTrue(try store.applyFullListing([meta("a", modified: 999, favorite: true)], token: Data([5]), auth: 3))
    }

    func testApplyDeltaReportsChanges() throws {
        let store = try IndexStore(path: path)
        try store.applyFullListing([meta("a"), meta("b")], token: Data([1]))
        XCTAssertFalse(try store.applyDelta(changed: [], deleted: [], token: Data([2])))
        XCTAssertFalse(try store.applyDelta(changed: [meta("a")], deleted: ["khong-co"], token: Data([3])))
        XCTAssertTrue(try store.applyDelta(changed: [], deleted: ["b"], token: Data([4])))
        XCTAssertEqual(try store.counts(algoVersion: 1).images, 1)
    }

    func testListedAuthRoundTripAndMigrationDefault() throws {
        let store = try IndexStore(path: path)
        XCTAssertNil(try store.scanState().listedAuth)
        try store.applyFullListing([meta("a")], token: Data([1]), auth: 4)
        XCTAssertEqual(try store.scanState().listedAuth, 4)
        // applyDelta không đổi quyền đã ghi.
        try store.applyDelta(changed: [], deleted: [], token: Data([2]))
        XCTAssertEqual(try store.scanState().listedAuth, 4)
        try store.resetAll()
        XCTAssertNil(try store.scanState().listedAuth)
    }

    func testBrokenIndexFileIsRecreatedInsteadOfBlockingTheApp() throws {
        try Data(repeating: 0x41, count: 8192).write(to: URL(fileURLWithPath: path))
        let store = try IndexStore.openRecreatingIfBroken(path: path)
        try store.applyFullListing([meta("a")], token: Data([1]))
        XCTAssertEqual(try store.counts(algoVersion: 1).images, 1)
    }
}
