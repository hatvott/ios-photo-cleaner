import Foundation
import Photos
import PhotoCleanerCore

struct ScanConfig: Sendable {
    /// Số ảnh mỗi lô (200-500, giả định khởi đầu 200; chốt bằng Instruments ở M2).
    var batchSize: Int = 200
    /// Số tác vụ đồng thời, giới hạn trong 2...4 (giả định 3).
    var maxConcurrent: Int = 3
    var algoVersion: Int
    var blurGrid: Int
}

enum ScanMode: Sendable {
    /// Lần quét trong app: nếu chưa có token thì liệt kê toàn bộ thư viện.
    case full
    /// Quét nền: chỉ xử lý thay đổi từ lần quét đầy đủ trước; chưa có lần đó thì bỏ qua.
    case incrementalOnly
}

struct ScanProgress: Sendable, Equatable {
    enum Phase: Sendable, Equatable {
        case idle, preparing, analyzing, finished, skipped, pausedThermal, cancelled, failed
    }
    var phase: Phase = .idle
    var total: Int = 0
    var analyzed: Int = 0
    /// Ảnh chưa đọc được thumbnail (thường chỉ nằm trên iCloud). Dùng báo độ phủ.
    var unavailable: Int = 0
    var message: String?

    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(analyzed + unavailable) / Double(total))
    }
}

/// Phân tích 1 ảnh từ đúng 1 thumbnail: hash + điểm nét + tương phản.
struct AssetAnalyzer: Sendable {
    enum Outcome: Sendable {
        case analyzed(AnalysisRecord)
        case unavailable(String)
    }

    let library: PhotoLibraryService
    let blurGrid: Int

    func analyze(_ id: String) async -> Outcome {
        guard let image = await library.loadThumbnail(localIdentifier: id) else { return .unavailable(id) }
        return autoreleasepool { () -> Outcome in
            guard let gray = PhotoLibraryService.grayImage(from: image),
                  let hash = PerceptualHash.compute(gray: gray.pixels, width: gray.width, height: gray.height),
                  let blur = BlurMetric.analyze(
                    gray: gray.pixels, width: gray.width, height: gray.height, grid: blurGrid
                  )
            else { return .unavailable(id) }
            return .analyzed(AnalysisRecord(
                id: id, phash: hash, blurScore: blur.sharpestCellScore, contrast: blur.contrast
            ))
        }
    }
}

/// Điều phối quét: lô, đồng thời giới hạn, theo dõi nhiệt, lưu tiến độ từng lô, quét tăng dần.
/// Tiếp tục sau khi bị tắt: ảnh chưa có `analyzedAt` trong chỉ mục chính là phần còn lại.
/// Hủy bằng cách hủy Task đang gọi `run` (Task.isCancelled).
actor ScanCoordinator {
    private let library: PhotoLibraryService
    private let store: IndexStore
    private let config: ScanConfig
    private var isRunning = false

    init(library: PhotoLibraryService, store: IndexStore, config: ScanConfig) {
        self.library = library
        self.store = store
        self.config = config
    }

    func run(mode: ScanMode, onProgress: @escaping @Sendable (ScanProgress) -> Void) async -> ScanProgress {
        guard !isRunning else { return makeProgress(.failed, "Đang có lần quét khác") }
        isRunning = true
        defer { isRunning = false }

        do {
            try store.clearUnavailableFlags()
            emit(.preparing, nil, onProgress)
            guard try prepareIndex(mode: mode) else {
                return emit(.skipped, "Chưa có lần quét đầy đủ, bỏ qua quét nền", onProgress)
            }

            while true {
                if Task.isCancelled { return emit(.cancelled, nil, onProgress) }
                if isOverheated() {
                    return emit(.pausedThermal, "Máy nóng, tạm dừng quét. Mở lại sau khi máy nguội", onProgress)
                }
                let ids = try store.pendingIds(algoVersion: config.algoVersion, limit: config.batchSize * 2)
                if ids.isEmpty { break }

                let current = Array(ids.prefix(config.batchSize))
                let upcoming = Array(ids.dropFirst(config.batchSize))
                library.startCaching(ids: upcoming)
                let outcomes = await analyzeBatch(current)
                library.stopCaching(ids: current)

                var analyses: [AnalysisRecord] = []
                var unavailable: [String] = []
                for outcome in outcomes {
                    switch outcome {
                    case .analyzed(let record): analyses.append(record)
                    case .unavailable(let id): unavailable.append(id)
                    }
                }
                // Lô bị hủy giữa chừng: ảnh không có kết quả chưa được ghi, sẽ quét lại lần sau.
                if analyses.isEmpty && unavailable.isEmpty && Task.isCancelled {
                    return emit(.cancelled, nil, onProgress)
                }
                try store.saveBatch(analyses: analyses, unavailable: unavailable, algoVersion: config.algoVersion)
                emit(.analyzing, nil, onProgress)
            }
            return emit(.finished, nil, onProgress)
        } catch {
            return emit(.failed, error.localizedDescription, onProgress)
        }
    }

    // MARK: - Tiến độ

    private func makeProgress(_ phase: ScanProgress.Phase, _ message: String?) -> ScanProgress {
        let counts = (try? store.counts(algoVersion: config.algoVersion))
            ?? IndexCounts(total: 0, analyzed: 0, unavailable: 0)
        return ScanProgress(
            phase: phase, total: counts.total, analyzed: counts.analyzed,
            unavailable: counts.unavailable, message: message
        )
    }

    @discardableResult
    private func emit(
        _ phase: ScanProgress.Phase, _ message: String?, _ onProgress: @Sendable (ScanProgress) -> Void
    ) -> ScanProgress {
        let progress = makeProgress(phase, message)
        onProgress(progress)
        return progress
    }

    // MARK: - Nhiệt, đồng thời

    private func isOverheated() -> Bool {
        let state = ProcessInfo.processInfo.thermalState
        return state == .serious || state == .critical
    }

    private func allowedConcurrency() -> Int {
        let base = min(4, max(2, config.maxConcurrent))
        return ProcessInfo.processInfo.thermalState == .fair ? 2 : base
    }

    private func analyzeBatch(_ ids: [String]) async -> [AssetAnalyzer.Outcome] {
        let analyzer = AssetAnalyzer(library: library, blurGrid: config.blurGrid)
        let limit = allowedConcurrency()
        return await withTaskGroup(of: AssetAnalyzer.Outcome.self) { group -> [AssetAnalyzer.Outcome] in
            var iterator = ids.makeIterator()
            var started = 0
            while started < limit, let id = iterator.next() {
                group.addTask { await analyzer.analyze(id) }
                started += 1
            }
            var results: [AssetAnalyzer.Outcome] = []
            results.reserveCapacity(ids.count)
            while let outcome = await group.next() {
                results.append(outcome)
                if Task.isCancelled { continue }
                if let id = iterator.next() {
                    group.addTask { await analyzer.analyze(id) }
                }
            }
            return results
        }
    }

    // MARK: - Chuẩn bị chỉ mục (đầy đủ hoặc tăng dần)

    /// Trả false nếu bị bỏ qua (chế độ nền chưa có lần quét đầy đủ).
    private func prepareIndex(mode: ScanMode) throws -> Bool {
        // Lấy token TRƯỚC khi liệt kê để không sót thay đổi xảy ra trong lúc quét.
        let newTokenData = Self.archiveToken(PHPhotoLibrary.shared().currentChangeToken)

        if let storedData = try store.changeToken(), let stored = Self.unarchiveToken(storedData) {
            if let delta = incrementalDelta(since: stored) {
                let metas = library.fetchMetas(localIdentifiers: Array(delta.changed))
                try store.syncMetadata(metas, removeMissing: false)
                try store.deleteAssets(ids: Array(delta.deleted))
                try store.saveChangeToken(newTokenData)
                return true
            }
            // Token hết hạn hoặc lỗi: rơi xuống quét đầy đủ theo localIdentifier + modificationDate.
        }
        if mode == .incrementalOnly { return false }

        let metas = library.fetchAllImageMetas()
        try store.syncMetadata(metas, removeMissing: true)
        try store.saveChangeToken(newTokenData)
        return true
    }

    /// TODO(Mac): kiểm chữ ký fetchPersistentChanges(since:) / changeDetails(for:) và các lỗi
    /// persistentChangeTokenExpired / persistentChangeDetailsUnavailable. Mọi lỗi đều coi là cần quét đầy đủ.
    private func incrementalDelta(since token: PHPersistentChangeToken) -> (changed: Set<String>, deleted: Set<String>)? {
        do {
            let result = try PHPhotoLibrary.shared().fetchPersistentChanges(since: token)
            var changed = Set<String>()
            var deleted = Set<String>()
            for change in result {
                let details = try change.changeDetails(for: .asset)
                changed.formUnion(details.insertedLocalIdentifiers)
                changed.formUnion(details.updatedLocalIdentifiers)
                deleted.formUnion(details.deletedLocalIdentifiers)
            }
            changed.subtract(deleted)
            return (changed, deleted)
        } catch {
            return nil
        }
    }

    private static func archiveToken(_ token: PHPersistentChangeToken) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
    }

    private static func unarchiveToken(_ data: Data) -> PHPersistentChangeToken? {
        try? NSKeyedUnarchiver.unarchivedObject(ofClass: PHPersistentChangeToken.self, from: data)
    }
}
