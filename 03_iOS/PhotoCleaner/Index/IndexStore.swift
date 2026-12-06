import Foundation
import GRDB

/// Kết quả phân tích một ảnh (từ 1 thumbnail).
struct AnalysisRecord: Sendable {
    let id: String
    let phash: UInt64
    /// Điểm nét của ô nét nhất.
    let blurScore: Double
    let contrast: Double
}

/// Một dòng đã phân tích, dùng dựng nhóm.
struct IndexedAsset: Sendable {
    let id: String
    let creationDate: Date?
    let pixelWidth: Int
    let pixelHeight: Int
    let isScreenshot: Bool
    let burstId: String?
    let phash: UInt64?
    let blurScore: Double?
    let contrast: Double?
}

struct StoredFeaturePrint: Sendable {
    let data: Data
    let revision: Int
    let elementType: Int
    let elementCount: Int
}

struct IndexCounts: Sendable, Equatable {
    var total: Int
    var analyzed: Int
    /// Ảnh chưa đọc được thumbnail (thường chỉ có trên iCloud); thử lại ở lần quét sau.
    var unavailable: Int
}

/// Chỉ mục SQLite (GRDB). Mọi thao tác ghi theo lô nằm trong 1 transaction.
/// Cột `cloudPending` nghĩa là "chưa đọc được thumbnail lần quét này", được xóa khi bắt đầu lần quét mới.
final class IndexStore: @unchecked Sendable {
    private let dbPool: DatabasePool

    init(path: String) throws {
        dbPool = try DatabasePool(path: path)
        try Self.migrator.migrate(dbPool)
    }

    /// Đặt tại Application Support/PhotoCleaner/index.sqlite.
    /// TODO(Mac): đặt isExcludedFromBackup cho file (chỉ mục dựng lại được); kiểm Data Protection class.
    static func defaultStore() throws -> IndexStore {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        )
        let dir = base.appendingPathComponent("PhotoCleaner", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return try IndexStore(path: dir.appendingPathComponent("index.sqlite").path)
    }

    private static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1_create_tables") { db in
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
        return migrator
    }

    // MARK: - Đồng bộ metadata

    /// Ghi metadata. Ảnh có modificationDate đổi bị xóa kết quả phân tích để tính lại.
    /// `removeMissing = true` (quét đầy đủ): xóa dòng không còn trong `metas`.
    func syncMetadata(_ metas: [AssetMeta], removeMissing: Bool) throws {
        try dbPool.write { db in
            let reset = try db.makeStatement(sql: """
                UPDATE assets SET phash = NULL, blurScore = NULL, contrast = NULL, featurePrint = NULL,
                    fpRevision = NULL, fpElementType = NULL, fpCount = NULL, analyzedAt = NULL,
                    algoVersion = NULL, cloudPending = 0
                WHERE localIdentifier = ? AND analyzedAt IS NOT NULL AND modificationDate IS NOT ?
                """)
            let upsert = try db.makeStatement(sql: """
                INSERT INTO assets (localIdentifier, creationDate, modificationDate, pixelWidth, pixelHeight,
                                    isScreenshot, burstId)
                VALUES (?, ?, ?, ?, ?, ?, ?)
                ON CONFLICT(localIdentifier) DO UPDATE SET
                    creationDate = excluded.creationDate,
                    modificationDate = excluded.modificationDate,
                    pixelWidth = excluded.pixelWidth,
                    pixelHeight = excluded.pixelHeight,
                    isScreenshot = excluded.isScreenshot,
                    burstId = excluded.burstId
                """)
            for m in metas {
                let created = m.creationDate?.timeIntervalSince1970
                let modified = m.modificationDate?.timeIntervalSince1970
                try reset.execute(arguments: [m.localIdentifier, modified])
                try upsert.execute(arguments: [
                    m.localIdentifier, created, modified, m.pixelWidth, m.pixelHeight, m.isScreenshot, m.burstId
                ])
            }
            if removeMissing {
                try db.execute(sql: "CREATE TEMP TABLE IF NOT EXISTS seen (id TEXT PRIMARY KEY)")
                try db.execute(sql: "DELETE FROM seen")
                let insertSeen = try db.makeStatement(sql: "INSERT OR IGNORE INTO seen (id) VALUES (?)")
                for m in metas { try insertSeen.execute(arguments: [m.localIdentifier]) }
                try db.execute(sql: "DELETE FROM assets WHERE localIdentifier NOT IN (SELECT id FROM seen)")
                try db.execute(sql: "DELETE FROM seen")
            }
        }
    }

    func deleteAssets(ids: [String]) throws {
        guard !ids.isEmpty else { return }
        try dbPool.write { db in
            let st = try db.makeStatement(sql: "DELETE FROM assets WHERE localIdentifier = ?")
            for id in ids { try st.execute(arguments: [id]) }
        }
    }

    // MARK: - Phân tích theo lô

    func clearUnavailableFlags() throws {
        try dbPool.write { db in
            try db.execute(sql: "UPDATE assets SET cloudPending = 0 WHERE cloudPending = 1")
        }
    }

    /// Ảnh chưa phân tích (hoặc phân tích bằng phiên bản thuật toán khác), mới nhất trước.
    func pendingIds(algoVersion: Int, limit: Int) throws -> [String] {
        try dbPool.read { db in
            try String.fetchAll(
                db,
                sql: """
                    SELECT localIdentifier FROM assets
                    WHERE cloudPending = 0 AND (analyzedAt IS NULL OR algoVersion IS NOT ?)
                    ORDER BY creationDate DESC LIMIT ?
                    """,
                arguments: [algoVersion, limit]
            )
        }
    }

    /// Ghi cả lô trong 1 transaction.
    func saveBatch(analyses: [AnalysisRecord], unavailable: [String], algoVersion: Int) throws {
        try dbPool.write { db in
            let now = Date().timeIntervalSince1970
            let update = try db.makeStatement(sql: """
                UPDATE assets SET phash = ?, blurScore = ?, contrast = ?, analyzedAt = ?, algoVersion = ?,
                    cloudPending = 0
                WHERE localIdentifier = ?
                """)
            for a in analyses {
                // UInt64 lưu dưới dạng Int64 cùng bit pattern.
                try update.execute(arguments: [
                    Int64(bitPattern: a.phash), a.blurScore, a.contrast, now, algoVersion, a.id
                ])
            }
            let flag = try db.makeStatement(sql: "UPDATE assets SET cloudPending = 1 WHERE localIdentifier = ?")
            for id in unavailable { try flag.execute(arguments: [id]) }
        }
    }

    func counts(algoVersion: Int) throws -> IndexCounts {
        try dbPool.read { db -> IndexCounts in
            let total = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM assets") ?? 0
            let analyzed = try Int.fetchOne(
                db,
                sql: "SELECT COUNT(*) FROM assets WHERE analyzedAt IS NOT NULL AND algoVersion = ?",
                arguments: [algoVersion]
            ) ?? 0
            let unavailable = try Int.fetchOne(db, sql: "SELECT COUNT(*) FROM assets WHERE cloudPending = 1") ?? 0
            return IndexCounts(total: total, analyzed: analyzed, unavailable: unavailable)
        }
    }

    // MARK: - Đọc để dựng nhóm

    func fetchIndexed(algoVersion: Int) throws -> [IndexedAsset] {
        try dbPool.read { db -> [IndexedAsset] in
            let rows = try Row.fetchAll(
                db,
                sql: """
                    SELECT localIdentifier, creationDate, pixelWidth, pixelHeight, isScreenshot, burstId,
                           phash, blurScore, contrast
                    FROM assets WHERE analyzedAt IS NOT NULL AND algoVersion = ?
                    """,
                arguments: [algoVersion]
            )
            return rows.map { row -> IndexedAsset in
                let id: String = row["localIdentifier"]
                let created: Double? = row["creationDate"]
                let width: Int = row["pixelWidth"]
                let height: Int = row["pixelHeight"]
                let screenshot: Bool = row["isScreenshot"]
                let burst: String? = row["burstId"]
                let rawHash: Int64? = row["phash"]
                let blur: Double? = row["blurScore"]
                let contrast: Double? = row["contrast"]
                return IndexedAsset(
                    id: id,
                    creationDate: created.map { Date(timeIntervalSince1970: $0) },
                    pixelWidth: width,
                    pixelHeight: height,
                    isScreenshot: screenshot,
                    burstId: burst,
                    phash: rawHash.map { UInt64(bitPattern: $0) },
                    blurScore: blur,
                    contrast: contrast
                )
            }
        }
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

    // MARK: - Trạng thái quét tăng dần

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
}
