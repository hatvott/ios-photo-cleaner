import Foundation
import GRDB

/// Kết quả phân tích một ảnh (từ 1 thumbnail).
struct AnalysisRecord: Sendable {
    let id: String
    /// Hash hướng gốc.
    let phash: UInt64
    /// Hash của ảnh xoay 90/180/270 độ theo chiều kim đồng hồ (đủ 3 phần tử, hoặc rỗng nếu không tính).
    let rotatedHashes: [UInt64]
    /// Hash vùng giữa ảnh (bỏ viền).
    let cropHash: UInt64?
    /// Điểm nét của ô nét nhất, trên ảnh chuẩn 128x128.
    let blurScore: Double
    let contrast: Double

    init(
        id: String, phash: UInt64, rotatedHashes: [UInt64] = [], cropHash: UInt64? = nil,
        blurScore: Double, contrast: Double
    ) {
        self.id = id
        self.phash = phash
        self.rotatedHashes = rotatedHashes
        self.cropHash = cropHash
        self.blurScore = blurScore
        self.contrast = contrast
    }
}

/// Lý do không đọc được thumbnail.
enum UnavailableReason: Int, Sendable {
    /// Ảnh gốc chỉ nằm trên iCloud (tắt mạng nên không lấy được).
    case iCloud = 1
    /// Lỗi khác hoặc hết thời gian chờ.
    case other = 2
}

struct UnavailableAsset: Sendable, Equatable {
    let id: String
    let reason: UnavailableReason
}

enum MediaKind: Int, Sendable {
    case image = 0
    case video = 1
}

/// Dung lượng của một tài sản. `isExact` false nghĩa là ước tính.
struct SizeRecord: Sendable, Equatable {
    let id: String
    let bytes: Int64
    let isExact: Bool
}

/// Một dòng đã phân tích, dùng dựng nhóm.
struct IndexedAsset: Sendable {
    let id: String
    let kind: MediaKind
    let creationDate: Date?
    let pixelWidth: Int
    let pixelHeight: Int
    let duration: Double?
    let isScreenshot: Bool
    let isFavorite: Bool
    let burstId: String?
    let phash: UInt64?
    let rotatedHashes: [UInt64]
    let cropHash: UInt64?
    let blurScore: Double?
    let contrast: Double?
    /// Nil nếu chưa biết (ảnh chưa tinh chỉnh dung lượng).
    let byteSize: Int64?
    let sizeIsExact: Bool
}

struct StoredFeaturePrint: Sendable {
    let data: Data
    let revision: Int
    let elementType: Int
    let elementCount: Int
}

/// Số liệu độ phủ lấy từ chỉ mục. Ảnh và video đếm riêng.
struct IndexCounts: Sendable, Equatable {
    /// Số ảnh trong chỉ mục (= số ảnh hệ thống cho phép app thấy; với Limited là số ảnh được cấp quyền).
    var images: Int = 0
    /// Ảnh đã có kết quả cùng algorithmVersion.
    var analyzed: Int = 0
    /// Ảnh chỉ nằm trên iCloud (không có thumbnail khi tắt mạng), tính ở lần quét gần nhất.
    var inCloud: Int = 0
    /// Ảnh không đọc được vì lý do khác.
    var unreadable: Int = 0
    var videos: Int = 0
    /// Video đã biết dung lượng (đúng hoặc ước tính).
    var videosSized: Int = 0

    var unavailable: Int { inCloud + unreadable }
}

/// Trạng thái quét lưu bền: dùng để quét tiếp sau khi app bị tắt.
struct ScanStateRecord: Sendable, Equatable {
    /// Đã liệt kê toàn bộ thư viện ít nhất một lần và còn token để quét tăng dần.
    var hasChangeToken: Bool
    var fullListingAt: Date?
    var lastRunAt: Date?
    /// Kết quả lần chạy gần nhất ("finished", "cancelled", "pausedThermal", "failed"...).
    var lastRunResult: String?
    /// Mã quyền ảnh (PHAuthorizationStatus.rawValue) lúc liệt kê đầy đủ gần nhất. Đổi quyền (Limited <-> đủ) thì token cũ
    /// không báo các ảnh vốn đã có nhưng trước đó app chưa thấy, nên phải liệt kê lại. Nil = chưa biết.
    var listedAuth: Int? = nil
}

/// Chỉ mục SQLite (GRDB). Mọi thao tác ghi theo lô nằm trong 1 transaction.
/// Cột `cloudPending` nghĩa là "chưa đọc được thumbnail lần quét này" (kèm `unavailableReason`),
/// được xóa khi bắt đầu lần quét mới. Tiến độ quét được suy ra từ chính bảng `assets`:
/// ảnh chưa có `analyzedAt` cùng `algoVersion` hiện hành là phần còn lại, nên tắt app giữa chừng chỉ mất tối đa 1 lô.
final class IndexStore: @unchecked Sendable {
    private let dbPool: DatabasePool

    init(path: String) throws {
        dbPool = try DatabasePool(path: path)
        try Self.makeMigrator().migrate(dbPool)
    }

    /// Đặt tại Application Support/PhotoCleaner/index.sqlite, loại khỏi bản sao lưu (chỉ mục dựng lại được).
    /// TODO(Mac): kiểm Data Protection class (mặc định completeUntilFirstUserAuthentication là đủ cho quét nền).
    static func defaultStore() throws -> IndexStore {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        var dir = base.appendingPathComponent("PhotoCleaner", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? dir.setResourceValues(values)
        return try openRecreatingIfBroken(path: dir.appendingPathComponent("index.sqlite").path)
    }

    /// Mở chỉ mục; tệp hỏng thật (SQLITE_CORRUPT/SQLITE_NOTADB) thì xóa tệp và tạo mới một lần (chỉ mục chỉ là bản nháp
    /// của thư viện ảnh, quét lại được). Lỗi tạm thời (BUSY, IOERR, FULL...) thì ném lên, không xóa kết quả quét hàng giờ.
    static func openRecreatingIfBroken(path: String) throws -> IndexStore {
        do {
            return try IndexStore(path: path)
        } catch let error as DatabaseError where error.resultCode == .SQLITE_CORRUPT || error.resultCode == .SQLITE_NOTADB {
            for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + suffix) }
            return try IndexStore(path: path)
        }
    }

    static let migrationV1 = "v1_create_tables"
    static let migrationV2 = "v2_video_rotation_progress"
    static let migrationV3 = "v3_listed_auth"
    static let migrationV4 = "v4_quality_cache"

    /// Internal để test chạy riêng từng migration (migrate(upTo:)).
    static func makeMigrator() -> DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration(migrationV1) { db in
            try db.create(table: "assets") { t in
                t.column("localIdentifier", .text).primaryKey()
                t.column("creationDate", .double)
                t.column("modificationDate", .double)
                t.column("pixelWidth", .integer).notNull().defaults(to: 0)
                t.column("pixelHeight", .integer).notNull().defaults(to: 0)
                t.column("isScreenshot", .boolean).notNull().defaults(to: false)
                t.column("burstId", .text)
                t.column("phash", .integer)
                t.column("blurScore", .double)
                t.column("contrast", .double)
                t.column("featurePrint", .blob)
                t.column("fpRevision", .integer)
                t.column("fpElementType", .integer)
                t.column("fpCount", .integer)
                t.column("analyzedAt", .double)
                t.column("algoVersion", .integer)
                t.column("cloudPending", .boolean).notNull().defaults(to: false)
            }
            try db.create(index: "assets_creationDate", on: "assets", columns: ["creationDate"])
            try db.create(table: "scan_state") { t in
                t.column("id", .integer).primaryKey()
                t.column("changeToken", .blob)
                t.column("updatedAt", .double)
            }
            try db.execute(sql: "INSERT INTO scan_state(id) VALUES (1)")
        }
        // v2: video, yêu thích, hash xoay/viền cắt, dung lượng, lý do không đọc được, trạng thái quét.
        // Ảnh đã phân tích ở bản cũ không có hash xoay: algorithmVersion tăng lên 2 nên chúng tự thành "chưa phân tích".
        // TODO(Mac): kiểm ALTER TABLE ADD COLUMN NOT NULL DEFAULT chạy đúng với GRDB 6 trên dữ liệu v1 thật.
        migrator.registerMigration(migrationV2) { db in
            try db.alter(table: "assets") { t in
                t.add(column: "mediaType", .integer).notNull().defaults(to: 0)
                t.add(column: "duration", .double)
                t.add(column: "isFavorite", .boolean).notNull().defaults(to: false)
                t.add(column: "phash90", .integer)
                t.add(column: "phash180", .integer)
                t.add(column: "phash270", .integer)
                t.add(column: "cropHash", .integer)
                t.add(column: "byteSize", .integer)
                t.add(column: "sizeExact", .boolean).notNull().defaults(to: false)
                t.add(column: "unavailableReason", .integer)
            }
            try db.create(index: "assets_mediaType", on: "assets", columns: ["mediaType"])
            try db.alter(table: "scan_state") { t in
                t.add(column: "fullListingAt", .double)
                t.add(column: "lastRunAt", .double)
                t.add(column: "lastRunResult", .text)
            }
        }
        // v3: nhớ quyền ảnh lúc liệt kê đầy đủ để phát hiện đổi quyền (Limited <-> đủ) và liệt kê lại.
        migrator.registerMigration(migrationV3) { db in
            try db.alter(table: "scan_state") { t in
                t.add(column: "listedAuth", .integer)
            }
        }
        // v4: cache tín hiệu mặt/mắt (Vision) theo ảnh; hợp lệ khi modificationDate khớp lúc chấm.
        migrator.registerMigration(migrationV4) { db in
            try db.create(table: "quality") { t in
                t.column("localIdentifier", .text).primaryKey()
                t.column("modificationDate", .double)
                t.column("face", .double)
                t.column("eyes", .double)
                t.column("version", .integer).notNull().defaults(to: 0)
            }
        }
        return migrator
    }

    // MARK: - Đồng bộ metadata

    /// Ghi metadata. Ảnh/video có modificationDate đổi bị xóa kết quả phân tích và dung lượng để tính lại.
    /// `removeMissing = true` (quét đầy đủ): xóa dòng không còn trong `metas`.
    /// Trả số dòng thật sự thêm/đổi/xóa (0 = chỉ mục không đổi gì, không cần dựng lại kết quả).
    @discardableResult
    func syncMetadata(_ metas: [AssetMeta], removeMissing: Bool) throws -> Int {
        try dbPool.write { db -> Int in
            try Self.syncMetadata(db, metas, removeMissing: removeMissing)
        }
    }

    /// Liệt kê đầy đủ: đồng bộ metadata VÀ lưu token trong cùng 1 transaction
    /// (tắt app giữa chừng không để lại trạng thái "có token nhưng thiếu metadata").
    /// `auth` là mã quyền ảnh lúc liệt kê. Trả true nếu chỉ mục có thay đổi so với trước.
    @discardableResult
    func applyFullListing(_ metas: [AssetMeta], token: Data?, auth: Int? = nil) throws -> Bool {
        try dbPool.write { db -> Bool in
            let changes = try Self.syncMetadata(db, metas, removeMissing: true)
            let now = Date().timeIntervalSince1970
            try db.execute(
                sql: "UPDATE scan_state SET changeToken = ?, updatedAt = ?, fullListingAt = ?, listedAuth = ? WHERE id = 1",
                arguments: [token, now, now, auth]
            )
            return changes > 0
        }
    }

    /// Áp thay đổi tăng dần và lưu token mới trong cùng 1 transaction. Trả true nếu chỉ mục có thay đổi.
    @discardableResult
    func applyDelta(changed: [AssetMeta], deleted: [String], token: Data?) throws -> Bool {
        try dbPool.write { db -> Bool in
            var changes = try Self.syncMetadata(db, changed, removeMissing: false)
            let del = try db.makeStatement(sql: "DELETE FROM assets WHERE localIdentifier = ?")
            for id in deleted {
                try del.execute(arguments: [id])
                changes += db.changesCount
            }
            try db.execute(
                sql: "UPDATE scan_state SET changeToken = ?, updatedAt = ? WHERE id = 1",
                arguments: [token, Date().timeIntervalSince1970]
            )
            return changes > 0
        }
    }

    private static func syncMetadata(_ db: Database, _ metas: [AssetMeta], removeMissing: Bool) throws -> Int {
        var changes = 0
        let reset = try db.makeStatement(sql: """
            UPDATE assets SET phash = NULL, phash90 = NULL, phash180 = NULL, phash270 = NULL, cropHash = NULL,
                blurScore = NULL, contrast = NULL, featurePrint = NULL,
                fpRevision = NULL, fpElementType = NULL, fpCount = NULL, analyzedAt = NULL,
                algoVersion = NULL, cloudPending = 0, unavailableReason = NULL,
                byteSize = NULL, sizeExact = 0
            WHERE localIdentifier = ? AND modificationDate IS NOT ?
              AND (analyzedAt IS NOT NULL OR byteSize IS NOT NULL OR cloudPending = 1)
            """)
        // WHERE ở nhánh DO UPDATE: dòng không đổi thì không tính là thay đổi (db.changesCount = 0).
        let upsert = try db.makeStatement(sql: """
            INSERT INTO assets (localIdentifier, creationDate, modificationDate, pixelWidth, pixelHeight,
                                isScreenshot, burstId, mediaType, duration, isFavorite)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(localIdentifier) DO UPDATE SET
                creationDate = excluded.creationDate,
                modificationDate = excluded.modificationDate,
                pixelWidth = excluded.pixelWidth,
                pixelHeight = excluded.pixelHeight,
                isScreenshot = excluded.isScreenshot,
                burstId = excluded.burstId,
                mediaType = excluded.mediaType,
                duration = excluded.duration,
                isFavorite = excluded.isFavorite
            WHERE assets.creationDate IS NOT excluded.creationDate
               OR assets.modificationDate IS NOT excluded.modificationDate
               OR assets.pixelWidth IS NOT excluded.pixelWidth
               OR assets.pixelHeight IS NOT excluded.pixelHeight
               OR assets.isScreenshot IS NOT excluded.isScreenshot
               OR assets.burstId IS NOT excluded.burstId
               OR assets.mediaType IS NOT excluded.mediaType
               OR assets.duration IS NOT excluded.duration
               OR assets.isFavorite IS NOT excluded.isFavorite
            """)
        for m in metas {
            let created = m.creationDate?.timeIntervalSince1970
            let modified = m.modificationDate?.timeIntervalSince1970
            // reset phải chạy TRƯỚC upsert (so modificationDate cũ với mới).
            try reset.execute(arguments: [m.localIdentifier, modified])
            changes += db.changesCount
            try upsert.execute(arguments: [
                m.localIdentifier, created, modified, m.pixelWidth, m.pixelHeight, m.isScreenshot, m.burstId,
                m.kind.rawValue, m.duration, m.isFavorite
            ])
            changes += db.changesCount
        }
        if removeMissing {
            try db.execute(sql: "CREATE TEMP TABLE IF NOT EXISTS seen (id TEXT PRIMARY KEY)")
            try db.execute(sql: "DELETE FROM seen")
            let insertSeen = try db.makeStatement(sql: "INSERT OR IGNORE INTO seen (id) VALUES (?)")
            for m in metas { try insertSeen.execute(arguments: [m.localIdentifier]) }
            try db.execute(sql: "DELETE FROM assets WHERE localIdentifier NOT IN (SELECT id FROM seen)")
            changes += db.changesCount
            try db.execute(sql: "DELETE FROM seen")
        }
        return changes
    }

    /// Xóa toàn bộ chỉ mục (ảnh, kết quả phân tích, feature print) và trạng thái quét: lần quét sau làm lại từ đầu.
    /// Không đụng tới ảnh trong thư viện; chỉ mục dựng lại được.
    func resetAll() throws {
        try dbPool.write { db in
            try db.execute(sql: "DELETE FROM assets")
            try db.execute(sql: "DELETE FROM quality")
            try db.execute(
                sql: """
                    UPDATE scan_state SET changeToken = NULL, fullListingAt = NULL, lastRunAt = NULL,
                        lastRunResult = NULL, listedAuth = NULL, updatedAt = ? WHERE id = 1
                    """,
                arguments: [Date().timeIntervalSince1970]
            )
        }
    }

    func deleteAssets(ids: [String]) throws {
        guard !ids.isEmpty else { return }
        try dbPool.write { db in
            let st = try db.makeStatement(sql: "DELETE FROM assets WHERE localIdentifier = ?")
            let stQ = try db.makeStatement(sql: "DELETE FROM quality WHERE localIdentifier = ?")
            for id in ids { try st.execute(arguments: [id]); try stQ.execute(arguments: [id]) }
        }
    }

    // MARK: - Phân tích theo lô

    func clearUnavailableFlags() throws {
        try dbPool.write { db in
            try db.execute(sql: "UPDATE assets SET cloudPending = 0, unavailableReason = NULL WHERE cloudPending = 1")
        }
    }

    /// Ảnh (không phải video) chưa phân tích hoặc phân tích bằng phiên bản thuật toán khác, mới nhất trước.
    func pendingIds(algoVersion: Int, limit: Int) throws -> [String] {
        try dbPool.read { db in
            try String.fetchAll(
                db,
                sql: """
                    SELECT localIdentifier FROM assets
                    WHERE mediaType = 0 AND cloudPending = 0 AND (analyzedAt IS NULL OR algoVersion IS NOT ?)
                    ORDER BY creationDate DESC LIMIT ?
                    """,
                arguments: [algoVersion, limit]
            )
        }
    }

    /// Ghi cả lô trong 1 transaction.
    func saveBatch(analyses: [AnalysisRecord], unavailable: [UnavailableAsset], algoVersion: Int) throws {
        try dbPool.write { db in
            let now = Date().timeIntervalSince1970
            let update = try db.makeStatement(sql: """
                UPDATE assets SET phash = ?, phash90 = ?, phash180 = ?, phash270 = ?, cropHash = ?,
                    blurScore = ?, contrast = ?, analyzedAt = ?, algoVersion = ?,
                    cloudPending = 0, unavailableReason = NULL
                WHERE localIdentifier = ?
                """)
            for a in analyses {
                // UInt64 lưu dưới dạng Int64 cùng bit pattern.
                let rot: [Int64?] = (0..<3).map { i in
                    i < a.rotatedHashes.count ? Int64(bitPattern: a.rotatedHashes[i]) : nil
                }
                try update.execute(arguments: [
                    Int64(bitPattern: a.phash), rot[0], rot[1], rot[2],
                    a.cropHash.map { Int64(bitPattern: $0) },
                    a.blurScore, a.contrast, now, algoVersion, a.id
                ])
            }
            let flag = try db.makeStatement(sql: """
                UPDATE assets SET cloudPending = 1, unavailableReason = ? WHERE localIdentifier = ?
                """)
            for u in unavailable { try flag.execute(arguments: [u.reason.rawValue, u.id]) }
        }
    }

    func counts(algoVersion: Int) throws -> IndexCounts {
        try dbPool.read { db -> IndexCounts in
            guard let row = try Row.fetchOne(db, sql: """
                SELECT
                  SUM(CASE WHEN mediaType = 0 THEN 1 ELSE 0 END) AS images,
                  SUM(CASE WHEN mediaType = 0 AND analyzedAt IS NOT NULL AND algoVersion = ? THEN 1 ELSE 0 END) AS analyzed,
                  SUM(CASE WHEN mediaType = 0 AND cloudPending = 1 AND unavailableReason = 1 THEN 1 ELSE 0 END) AS inCloud,
                  SUM(CASE WHEN mediaType = 0 AND cloudPending = 1
                            AND (unavailableReason IS NULL OR unavailableReason <> 1) THEN 1 ELSE 0 END) AS unreadable,
                  SUM(CASE WHEN mediaType = 1 THEN 1 ELSE 0 END) AS videos,
                  SUM(CASE WHEN mediaType = 1 AND byteSize IS NOT NULL THEN 1 ELSE 0 END) AS videosSized
                FROM assets
                """, arguments: [algoVersion]) else { return IndexCounts() }
            // SUM trên bảng rỗng trả NULL.
            let images: Int? = row["images"]
            let analyzed: Int? = row["analyzed"]
            let inCloud: Int? = row["inCloud"]
            let unreadable: Int? = row["unreadable"]
            let videos: Int? = row["videos"]
            let videosSized: Int? = row["videosSized"]
            return IndexCounts(
                images: images ?? 0, analyzed: analyzed ?? 0, inCloud: inCloud ?? 0,
                unreadable: unreadable ?? 0, videos: videos ?? 0, videosSized: videosSized ?? 0
            )
        }
    }

    // MARK: - Dung lượng

    /// Video chưa biết dung lượng (đúng hoặc ước tính). Kèm thông tin để ước tính khi không đọc được.
    func videosNeedingSize(limit: Int) throws -> [(id: String, duration: Double?, width: Int, height: Int)] {
        try dbPool.read { db in
            try Row.fetchAll(
                db,
                sql: """
                    SELECT localIdentifier, duration, pixelWidth, pixelHeight FROM assets
                    WHERE mediaType = 1 AND byteSize IS NULL LIMIT ?
                    """,
                arguments: [limit]
            ).map { row in
                let id: String = row["localIdentifier"]
                let duration: Double? = row["duration"]
                let w: Int = row["pixelWidth"]
                let h: Int = row["pixelHeight"]
                return (id, duration, w, h)
            }
        }
    }

    func saveSizes(_ sizes: [SizeRecord]) throws {
        guard !sizes.isEmpty else { return }
        try dbPool.write { db in
            let st = try db.makeStatement(sql: "UPDATE assets SET byteSize = ?, sizeExact = ? WHERE localIdentifier = ?")
            for s in sizes { try st.execute(arguments: [s.bytes, s.isExact, s.id]) }
        }
    }

    // MARK: - Đọc để dựng nhóm

    /// Ảnh đã phân tích bằng `algoVersion`.
    func fetchIndexedImages(algoVersion: Int) throws -> [IndexedAsset] {
        try fetchIndexed(where: "mediaType = 0 AND analyzedAt IS NOT NULL AND algoVersion = ?", arguments: [algoVersion])
    }

    /// Ảnh chụp màn hình theo cờ PhotoKit, kể cả ảnh chưa phân tích (hiện sớm khi đang quét).
    func fetchScreenshots() throws -> [IndexedAsset] {
        try fetchIndexed(where: "mediaType = 0 AND isScreenshot = 1", arguments: [])
    }

    func fetchVideos() throws -> [IndexedAsset] {
        try fetchIndexed(where: "mediaType = 1", arguments: [])
    }

    /// Đọc bằng cursor: không giữ đồng thời 50.000 Row và mảng kết quả (đỉnh bộ nhớ gần gấp đôi).
    private func fetchIndexed(where clause: String, arguments: StatementArguments) throws -> [IndexedAsset] {
        try dbPool.read { db -> [IndexedAsset] in
            let cursor = try Row.fetchCursor(
                db,
                sql: """
                    SELECT localIdentifier, mediaType, creationDate, pixelWidth, pixelHeight, duration,
                           isScreenshot, isFavorite, burstId, phash, phash90, phash180, phash270, cropHash,
                           blurScore, contrast, byteSize, sizeExact
                    FROM assets WHERE \(clause)
                    """,
                arguments: arguments
            )
            var out: [IndexedAsset] = []
            while let row = try cursor.next() {
                out.append(Self.indexedAsset(from: row))
            }
            return out
        }
    }

    private static func indexedAsset(from row: Row) -> IndexedAsset {
        let id: String = row["localIdentifier"]
        let media: Int = row["mediaType"]
        let created: Double? = row["creationDate"]
        let width: Int = row["pixelWidth"]
        let height: Int = row["pixelHeight"]
        let duration: Double? = row["duration"]
        let screenshot: Bool = row["isScreenshot"]
        let favorite: Bool = row["isFavorite"]
        let burst: String? = row["burstId"]
        let h0: Int64? = row["phash"]
        let h90: Int64? = row["phash90"]
        let h180: Int64? = row["phash180"]
        let h270: Int64? = row["phash270"]
        let crop: Int64? = row["cropHash"]
        let blur: Double? = row["blurScore"]
        let contrast: Double? = row["contrast"]
        let size: Int64? = row["byteSize"]
        let exact: Bool = row["sizeExact"]
        // Chỉ dùng hash xoay khi đủ cả 3 hướng.
        var rotated: [UInt64] = []
        if let h90, let h180, let h270 {
            rotated = [UInt64(bitPattern: h90), UInt64(bitPattern: h180), UInt64(bitPattern: h270)]
        }
        return IndexedAsset(
            id: id,
            kind: MediaKind(rawValue: media) ?? .image,
            creationDate: created.map { Date(timeIntervalSince1970: $0) },
            pixelWidth: width,
            pixelHeight: height,
            duration: duration,
            isScreenshot: screenshot,
            isFavorite: favorite,
            burstId: burst,
            phash: h0.map { UInt64(bitPattern: $0) },
            rotatedHashes: rotated,
            cropHash: crop.map { UInt64(bitPattern: $0) },
            blurScore: blur,
            contrast: contrast,
            byteSize: size,
            sizeIsExact: exact
        )
    }

    // MARK: - Feature print

    func featurePrint(id: String) throws -> StoredFeaturePrint? {
        try dbPool.read { db -> StoredFeaturePrint? in
            guard let row = try Row.fetchOne(
                db,
                sql: "SELECT featurePrint, fpRevision, fpElementType, fpCount FROM assets WHERE localIdentifier = ?",
                arguments: [id]
            ) else { return nil }
            let data: Data? = row["featurePrint"]
            let revision: Int? = row["fpRevision"]
            let elementType: Int? = row["fpElementType"]
            let count: Int? = row["fpCount"]
            guard let data, let revision else { return nil }
            return StoredFeaturePrint(
                data: data, revision: revision, elementType: elementType ?? 0, elementCount: count ?? 0
            )
        }
    }

    func saveFeaturePrints(_ items: [(String, FeaturePrintData)]) throws {
        try dbPool.write { db in
            let st = try db.makeStatement(sql: """
                UPDATE assets SET featurePrint = ?, fpRevision = ?, fpElementType = ?, fpCount = ?
                WHERE localIdentifier = ?
                """)
            for (id, fp) in items {
                try st.execute(arguments: [fp.data, fp.revision, fp.elementType, fp.elementCount, id])
            }
        }
    }

    // MARK: - Cache chất lượng (mặt, mắt)

    /// Tín hiệu đã chấm còn hợp lệ (cùng version, ảnh chưa sửa). Có dòng nhưng face/eyes nil = đã chấm, không có mặt.
    func cachedQuality(ids: [String], version: Int) throws -> [String: (face: Double?, eyes: Double?)] {
        guard !ids.isEmpty else { return [:] }
        return try dbPool.read { db in
            var out: [String: (face: Double?, eyes: Double?)] = [:]
            let st = try db.makeStatement(sql: """
                SELECT q.face, q.eyes FROM quality q JOIN assets a ON a.localIdentifier = q.localIdentifier
                WHERE q.localIdentifier = ? AND q.version = ? AND q.modificationDate IS a.modificationDate
                """)
            for id in ids {
                if let row = try Row.fetchOne(st, arguments: [id, version]) {
                    out[id] = (row["face"], row["eyes"])
                }
            }
            return out
        }
    }

    func saveQuality(_ items: [(id: String, face: Double?, eyes: Double?)], version: Int) throws {
        guard !items.isEmpty else { return }
        try dbPool.write { db in
            let st = try db.makeStatement(sql: """
                INSERT OR REPLACE INTO quality (localIdentifier, modificationDate, face, eyes, version)
                SELECT localIdentifier, modificationDate, ?, ?, ? FROM assets WHERE localIdentifier = ?
                """)
            for i in items { try st.execute(arguments: [i.face, i.eyes, version, i.id]) }
        }
    }

    // MARK: - Trạng thái quét (tăng dần, quét tiếp)

    func changeToken() throws -> Data? {
        try dbPool.read { db -> Data? in
            guard let row = try Row.fetchOne(db, sql: "SELECT changeToken FROM scan_state WHERE id = 1") else {
                return nil
            }
            let token: Data? = row["changeToken"]
            return token
        }
    }

    func saveChangeToken(_ token: Data?) throws {
        try dbPool.write { db in
            try db.execute(
                sql: "UPDATE scan_state SET changeToken = ?, updatedAt = ? WHERE id = 1",
                arguments: [token, Date().timeIntervalSince1970]
            )
        }
    }

    /// Buộc lần quét sau liệt kê lại toàn bộ thư viện (token hết hạn, người dùng đổi vùng Limited...).
    /// Kết quả phân tích đã có được giữ (so theo localIdentifier + modificationDate).
    func invalidateChangeToken() throws {
        try saveChangeToken(nil)
    }

    func scanState() throws -> ScanStateRecord {
        try dbPool.read { db -> ScanStateRecord in
            let row = try Row.fetchOne(
                db, sql: "SELECT changeToken, fullListingAt, lastRunAt, lastRunResult, listedAuth FROM scan_state WHERE id = 1"
            )
            // Cột có thể NULL: lấy bằng kiểu Optional để không crash.
            let token: Data? = row.flatMap { $0["changeToken"] }
            let full: Double? = row.flatMap { $0["fullListingAt"] }
            let last: Double? = row.flatMap { $0["lastRunAt"] }
            let result: String? = row.flatMap { $0["lastRunResult"] }
            let auth: Int? = row.flatMap { $0["listedAuth"] }
            return ScanStateRecord(
                hasChangeToken: token != nil,
                fullListingAt: full.map { Date(timeIntervalSince1970: $0) },
                lastRunAt: last.map { Date(timeIntervalSince1970: $0) },
                lastRunResult: result,
                listedAuth: auth
            )
        }
    }

    func markRunFinished(result: String) throws {
        try dbPool.write { db in
            try db.execute(
                sql: "UPDATE scan_state SET lastRunAt = ?, lastRunResult = ? WHERE id = 1",
                arguments: [Date().timeIntervalSince1970, result]
            )
        }
    }
}
