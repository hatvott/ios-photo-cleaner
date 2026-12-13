import Foundation
import Photos
import os
import PhotoCleanerCore

struct ScanConfig: Sendable {
    /// Số ảnh mỗi lần ghi (giả định 16). Mỗi lần ghi 1 transaction rồi báo tiến độ, nên đây cũng là bước nhảy của
    /// tiến độ trên màn hình và phần việc tối đa mất khi app bị tắt đột ngột. Lô 200 làm app trông như treo.
    var batchSize: Int = 16
    /// Số id lấy từ chỉ mục mỗi lượt (fetch PHAsset 1 lần cho cả lượt). Trong một lượt ảnh chạy nối đuôi:
    /// xong ảnh nào bắt đầu ảnh mới ngay, không chờ ảnh chậm nhất của lô như trước.
    var chunkSize: Int = 128
    /// Số ảnh xử lý đồng thời khi máy mát. Nil = theo số nhân CPU, trong 2...6. Máy hơi ấm (.fair) giảm còn 2.
    var maxConcurrent: Int? = nil
    var algoVersion: Int
    var blurGrid: Int
    /// Cạnh ảnh chuẩn đo độ nét (128 khớp Android).
    var blurSide: Int = BlurMetric.standardSide
    /// Số video xử lý dung lượng mỗi lượt ghi.
    var videoSizeBatch: Int = 20
}

enum ScanMode: Sendable {
    /// Lần quét trong app: nếu chưa có token thì liệt kê toàn bộ thư viện.
    case full
    /// Quét nền: chỉ xử lý thay đổi từ lần quét đầy đủ trước; chưa có lần đó thì bỏ qua.
    case incrementalOnly
}

/// Số đo của lần quét gần nhất, để biết chậm vì đâu khi chạy trên máy thật (hiện ở mục "Đo đạc" bản DEBUG).
/// Lưu UserDefaults nên còn sau khi tắt app. Không rời khỏi máy.
final class ScanMetrics: @unchecked Sendable {
    static let shared = ScanMetrics()

    struct Values: Codable, Equatable {
        var photos = 0
        var seconds: Double = 0
        var inCloud = 0
        var timeouts = 0
        var groupingSeconds: Double = 0
        var videoSeconds: Double = 0
        /// Phần của groupingSeconds dùng để tạo feature print (còn lại: lọc hash, so nhóm, đọc chỉ mục).
        var featurePrintSeconds: Double = 0
        /// Phần của groupingSeconds dùng chấm chất lượng (mặt, mắt); ảnh đã có cache không tốn thời gian.
        var qualitySeconds: Double = 0
        var videoCount = 0
        /// Tổng thời gian chờ PhotoKit trả thumbnail và tổng thời gian tính hash/độ nét (cộng mọi luồng).
        var thumbnailWaitSeconds: Double = 0
        var computeSeconds: Double = 0
        /// Số ảnh xử lý đồng thời của lần quét.
        var concurrency = 0
        /// Số feature print phải tính mới ở bước gom nhóm (không tính bản đã có trong cache).
        var featurePrintComputed = 0

        /// Trung bình mỗi ảnh (mili giây).
        var waitMsPerPhoto: Double { photos > 0 ? thumbnailWaitSeconds * 1000 / Double(photos) : 0 }
        var computeMsPerPhoto: Double { photos > 0 ? computeSeconds * 1000 / Double(photos) : 0 }

        var photosPerSecond: Double { seconds > 0 ? Double(photos) / seconds : 0 }
    }

    private let key = "scanMetrics"
    private let lock = NSLock()
    private let defaults: UserDefaults
    private var current: Values

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let data = defaults.data(forKey: key)
        current = data.flatMap { try? JSONDecoder().decode(Values.self, from: $0) } ?? Values()
    }

    var values: Values {
        lock.lock()
        defer { lock.unlock() }
        return current
    }

    func reset() { update { $0 = Values() } }

    func addBatch(photos: Int, inCloud: Int, seconds: Double) {
        update {
            $0.photos += photos
            $0.inCloud += inCloud
            $0.seconds += seconds
        }
    }

    func addTimeout() { update { $0.timeouts += 1 } }

    func addTiming(waitSeconds: Double, computeSeconds: Double, concurrency: Int) {
        update {
            $0.thumbnailWaitSeconds += waitSeconds
            $0.computeSeconds += computeSeconds
            $0.concurrency = concurrency
        }
    }

    func addFeaturePrintComputed(_ count: Int) { update { $0.featurePrintComputed += count } }

    func setGrouping(seconds: Double) { update { $0.groupingSeconds = seconds } }

    func setQuality(seconds: Double) { update { $0.qualitySeconds = seconds } }

    func setFeaturePrint(seconds: Double) { update { $0.featurePrintSeconds = seconds } }

    func addVideos(count: Int, seconds: Double) { update { $0.videoCount += count; $0.videoSeconds += seconds } }

    private func update(_ change: (inout Values) -> Void) {
        lock.lock()
        defer { lock.unlock() }
        change(&current)
        defaults.set(try? JSONEncoder().encode(current), forKey: key)
    }
}

struct ScanProgress: Sendable, Equatable {
    enum Phase: Sendable, Equatable {
        case idle, preparing, analyzing, sizingVideos
        case finished, skipped
        case pausedThermal, pausedBackground, cancelled
        /// Có lần quét khác đang chạy (vd quét nền).
        case busy
        case failed
    }
    var phase: Phase = .idle
    /// Số ảnh trong chỉ mục (không tính video).
    var total: Int = 0
    /// Ảnh đã có kết quả cùng algorithmVersion.
    var analyzed: Int = 0
    /// Ảnh chỉ nằm trên iCloud (tắt mạng nên không có thumbnail).
    var inCloud: Int = 0
    /// Ảnh không đọc được vì lý do khác.
    var unreadable: Int = 0
    var videos: Int = 0
    var videosSized: Int = 0
    var message: String?
    /// Lần chạy này đã thêm/sửa/xóa gì đó trong chỉ mục (metadata, kết quả phân tích, dung lượng video):
    /// kết quả nhóm đã dựng trước đó có thể cũ. False thì không cần dựng lại.
    var indexChanged: Bool = false

    var unavailable: Int { inCloud + unreadable }

    /// Tỷ lệ ảnh đã được xử lý xong (có kết quả hoặc đã biết là không đọc được).
    var fraction: Double {
        guard total > 0 else { return 0 }
        return min(1, Double(analyzed + unavailable) / Double(total))
    }

    var isPaused: Bool { phase == .pausedThermal || phase == .pausedBackground || phase == .cancelled }

    init(phase: Phase = .idle, counts: IndexCounts = IndexCounts(), message: String? = nil, indexChanged: Bool = false) {
        self.phase = phase
        self.total = counts.images
        self.analyzed = counts.analyzed
        self.inCloud = counts.inCloud
        self.unreadable = counts.unreadable
        self.videos = counts.videos
        self.videosSized = counts.videosSized
        self.message = message
        self.indexChanged = indexChanged
    }
}

/// Phân tích 1 ảnh từ đúng 1 thumbnail: 4 hash (gốc + 3 hướng xoay) + hash viền cắt + điểm nét chuẩn hóa + tương phản.
struct AssetAnalyzer: Sendable {
    enum Outcome: Sendable {
        case analyzed(AnalysisRecord)
        case unavailable(UnavailableAsset)
        /// Bị hủy trước khi có kết quả: không ghi gì, ảnh vẫn "chưa quét".
        case cancelled
    }

    let library: PhotoLibraryService
    let blurGrid: Int
    let blurSide: Int

    /// Kết quả kèm thời gian chờ thumbnail và thời gian tính, để biết chậm ở PhotoKit hay ở phần tính.
    struct Timed: Sendable {
        let outcome: Outcome
        let waitSeconds: Double
        let computeSeconds: Double
    }

    func analyzeTimed(_ id: String, asset: AssetRef?) async -> Timed {
        let t0 = ProcessInfo.processInfo.systemUptime
        let thumb = await library.loadThumbnailResult(localIdentifier: id, asset: asset)
        let t1 = ProcessInfo.processInfo.systemUptime
        let outcome = analyze(id, thumbnail: thumb)
        return Timed(outcome: outcome, waitSeconds: t1 - t0, computeSeconds: ProcessInfo.processInfo.systemUptime - t1)
    }

    func analyze(_ id: String) async -> Outcome {
        analyze(id, thumbnail: await library.loadThumbnailResult(localIdentifier: id))
    }

    private func analyze(_ id: String, thumbnail: ThumbnailResult) -> Outcome {
        switch thumbnail {
        case .cancelled:
            // Hủy thật thì không ghi; còn "cancelled" do hệ thống thì coi là lỗi để vòng quét luôn tiến lên.
            return Task.isCancelled ? .cancelled : .unavailable(UnavailableAsset(id: id, reason: .other))
        case .inCloud:
            return .unavailable(UnavailableAsset(id: id, reason: .iCloud))
        case .unavailable:
            return .unavailable(UnavailableAsset(id: id, reason: .other))
        case .image(let image):
            return autoreleasepool { () -> Outcome in
                guard let gray = PhotoLibraryService.grayImage(from: image),
                      let hashes = PerceptualHash.computeVariants(
                        gray: gray.pixels, width: gray.width, height: gray.height
                      ),
                      let blur = BlurMetric.analyzeNormalized(
                        gray: gray.pixels, width: gray.width, height: gray.height, side: blurSide, grid: blurGrid
                      )
                else { return .unavailable(UnavailableAsset(id: id, reason: .other)) }
                return .analyzed(AnalysisRecord(
                    id: id, phash: hashes.base, rotatedHashes: hashes.rotated, cropHash: hashes.crop,
                    blurScore: blur.sharpestCellScore, contrast: blur.contrast
                ))
            }
        }
    }
}

/// Điều phối quét: lô, đồng thời giới hạn, theo dõi nhiệt, lưu tiến độ từng lô, quét tăng dần, dung lượng video.
///
/// Quét tiếp sau khi app bị tắt: không cần con trỏ riêng. Phần còn lại luôn là "ảnh chưa có `analyzedAt` cùng
/// `algoVersion`" trong chỉ mục; token thay đổi được lưu cùng transaction với metadata. Gọi `run` lại là tiếp tục.
/// Hủy bằng cách hủy Task đang gọi `run`: các request thumbnail đang chờ bị hủy, kết quả đã tính của lô hiện tại
/// vẫn được ghi, rồi trả `.cancelled`.
actor ScanCoordinator {
    private let library: PhotoLibraryService
    private let store: IndexStore
    private let config: ScanConfig
    private var isRunning = false
    private var indexChangedThisRun = false
    private static let log = Logger(subsystem: "com.hatvott.photocleaner", category: "scan")

    init(library: PhotoLibraryService, store: IndexStore, config: ScanConfig) {
        self.library = library
        self.store = store
        self.config = config
    }

    /// Số liệu hiện tại từ chỉ mục, không quét gì.
    func snapshot(phase: ScanProgress.Phase = .idle) -> ScanProgress {
        makeProgress(phase, nil)
    }

    /// `retryUnavailable`: thử lại các ảnh lần trước không đọc được (iCloud, lỗi). Quét tự động (vào lại app, quét nền)
    /// đặt false: thư viện có hàng nghìn ảnh chỉ nằm trên iCloud thì mỗi lần mở app lại gọi PhotoKit cho từng ảnh vô ích.
    func run(
        mode: ScanMode, retryUnavailable: Bool = true, onProgress: @escaping @Sendable (ScanProgress) -> Void
    ) async -> ScanProgress {
        guard !isRunning else {
            return ScanProgress(phase: .busy, message: String(localized: "Another scan is already running (it may be the background scan).", comment: "Thông báo: đang có lần quét khác"))
        }
        isRunning = true
        indexChangedThisRun = false
        defer { isRunning = false }

        // Không có quyền (đã thu hồi khi app ở nền...) thì PhotoKit trả danh sách RỖNG; không được coi đó là "thư viện trống"
        // và xóa chỉ mục.
        let auth = PHPhotoLibrary.authorizationStatus(for: .readWrite)
        guard auth == .authorized || auth == .limited else {
            return finish(.skipped, String(localized: "Photo access is off, so scanning was skipped.", comment: "Quét bị bỏ qua vì không có quyền ảnh"), onProgress)
        }

        do {
            if retryUnavailable { try store.clearUnavailableFlags() }
            emit(.preparing, nil, onProgress)
            switch try prepareIndex(mode: mode, auth: auth) {
            case .skipped(let message):
                return finish(.skipped, message, onProgress)
            case .ready(let changed):
                if changed { indexChangedThisRun = true }
            }

            // 1. Ảnh. Không nạp trước (startCachingImages): giải mã hàng trăm ảnh song song với lúc phân tích gây giật.
            var metricsStarted = false
            while true {
                if Task.isCancelled { return finish(.cancelled, nil, onProgress) }
                if isOverheated() {
                    return finish(.pausedThermal, String(localized: "The device is warm, so scanning paused. Open the app again once it has cooled down.", comment: "Quét tạm dừng vì máy nóng"), onProgress)
                }
                let ids = try store.pendingIds(algoVersion: config.algoVersion, limit: max(config.batchSize, config.chunkSize))
                if ids.isEmpty { break }

                // Chỉ xóa số đo cũ khi lần này thật sự có ảnh để quét (mở lại app không làm mất số của lần trước).
                if !metricsStarted {
                    ScanMetrics.shared.reset()
                    metricsStarted = true
                }
                try await analyzeChunk(ids, onProgress)
            }

            // 2. Dung lượng video.
            if try await sizeVideos(onProgress) == false {
                return finish(.cancelled, nil, onProgress)
            }
            return finish(.finished, nil, onProgress)
        } catch {
            return finish(.failed, error.localizedDescription, onProgress)
        }
    }

    // MARK: - Tiến độ

    private func makeProgress(_ phase: ScanProgress.Phase, _ message: String?) -> ScanProgress {
        let counts = (try? store.counts(algoVersion: config.algoVersion)) ?? IndexCounts()
        return ScanProgress(phase: phase, counts: counts, message: message, indexChanged: indexChangedThisRun)
    }

    @discardableResult
    private func emit(
        _ phase: ScanProgress.Phase, _ message: String?, _ onProgress: @Sendable (ScanProgress) -> Void
    ) -> ScanProgress {
        let progress = makeProgress(phase, message)
        onProgress(progress)
        return progress
    }

    /// Kết thúc lần chạy: ghi kết quả vào chỉ mục (để UI biết lần quét gần nhất) rồi báo.
    private func finish(
        _ phase: ScanProgress.Phase, _ message: String?, _ onProgress: @Sendable (ScanProgress) -> Void
    ) -> ScanProgress {
        try? store.markRunFinished(result: String(describing: phase))
        return emit(phase, message, onProgress)
    }

    // MARK: - Nhiệt, đồng thời

    private func isOverheated() -> Bool {
        let state = ProcessInfo.processInfo.thermalState
        return state == .serious || state == .critical
    }

    private func allowedConcurrency() -> Int {
        let base = config.maxConcurrent ?? min(6, max(2, ProcessInfo.processInfo.activeProcessorCount))
        return ProcessInfo.processInfo.thermalState == .fair ? min(2, base) : max(1, base)
    }

    /// Phân tích một lượt id, chạy nối đuôi tối đa `allowedConcurrency()` ảnh; cứ đủ `batchSize` kết quả thì ghi
    /// 1 transaction và báo tiến độ. Bị hủy hoặc máy nóng: không bắt đầu ảnh mới, ghi phần đã có rồi trả về
    /// (vòng ngoài quyết định dừng). Lỗi ghi chỉ mục ném ra sau khi các ảnh đang chạy đã xong.
    private func analyzeChunk(_ ids: [String], _ onProgress: @escaping @Sendable (ScanProgress) -> Void) async throws {
        let refs = library.fetchAssetRefs(localIdentifiers: ids)
        let analyzer = AssetAnalyzer(library: library, blurGrid: config.blurGrid, blurSide: config.blurSide)
        let limit = allowedConcurrency()
        let flushEvery = max(1, config.batchSize)

        var analyses: [AnalysisRecord] = []
        var unavailable: [UnavailableAsset] = []
        var waitSum = 0.0
        var computeSum = 0.0
        var flushStart = ProcessInfo.processInfo.systemUptime
        var saveError: Error?

        // Luôn ghi phần đã có, kể cả khi đang bị hủy: không mất công đã làm.
        func flush() {
            guard !analyses.isEmpty || !unavailable.isEmpty else { return }
            do {
                try store.saveBatch(analyses: analyses, unavailable: unavailable, algoVersion: config.algoVersion)
            } catch {
                saveError = error
            }
            if !analyses.isEmpty { indexChangedThisRun = true }
            let now = ProcessInfo.processInfo.systemUptime
            ScanMetrics.shared.addBatch(
                photos: analyses.count + unavailable.count,
                inCloud: unavailable.filter { $0.reason == .iCloud }.count,
                seconds: now - flushStart
            )
            ScanMetrics.shared.addTiming(waitSeconds: waitSum, computeSeconds: computeSum, concurrency: limit)
            analyses.removeAll(keepingCapacity: true)
            unavailable.removeAll(keepingCapacity: true)
            waitSum = 0
            computeSum = 0
            flushStart = now
            emit(.analyzing, nil, onProgress)
        }

        await withTaskGroup(of: AssetAnalyzer.Timed.self) { group in
            var iterator = ids.makeIterator()
            var stopAdding = false
            func addNext() {
                guard let id = iterator.next() else { return }
                let ref = refs[id]
                group.addTask { await analyzer.analyzeTimed(id, asset: ref) }
            }
            for _ in 0..<limit { addNext() }
            while let timed = await group.next() {
                switch timed.outcome {
                case .analyzed(let record): analyses.append(record)
                case .unavailable(let u): unavailable.append(u)
                case .cancelled: break
                }
                waitSum += timed.waitSeconds
                computeSum += timed.computeSeconds
                if analyses.count + unavailable.count >= flushEvery {
                    flush()
                    if saveError != nil || isOverheated() { stopAdding = true }
                }
                // Bị hủy: không bắt đầu ảnh mới; các request đang chờ tự hủy qua withTaskCancellationHandler.
                if Task.isCancelled || stopAdding { continue }
                addNext()
            }
        }
        flush()
        if let saveError { throw saveError }
    }

    // MARK: - Dung lượng video

    /// Trả false nếu bị hủy giữa chừng. Video không đọc được dung lượng thì ước tính (đánh dấu không chính xác).
    private struct VideoToSize: Sendable { let id: String; let estimate: Int64 }
    private static let skipMeasureBelowBytes: Int64 = 10 * 1_048_576
    private static let videoConcurrency = 4

    private func sizeVideos(_ onProgress: @Sendable (ScanProgress) -> Void) async throws -> Bool {
        while true {
            if Task.isCancelled { return false }
            let pending = try store.videosNeedingSize(limit: config.videoSizeBatch)
            if pending.isEmpty { return true }
            emit(.sizingVideos, nil, onProgress)
            var records: [SizeRecord] = []
            let videoStart = ProcessInfo.processInfo.systemUptime
            defer { ScanMetrics.shared.addVideos(count: pending.count, seconds: ProcessInfo.processInfo.systemUptime - videoStart) }
            // Video ước tính dưới 10 MB (xa ngưỡng "video lớn" 50 MB) không cần mở từng tệp: ghi ước tính.
            // Còn lại đo song song tối đa 4 video (requestAVAsset chủ yếu chờ I/O, không tốn CPU).
            var toMeasure: [VideoToSize] = []
            for video in pending {
                let estimate = SizeEstimator.videoBytes(duration: video.duration ?? 0, pixelWidth: video.width, pixelHeight: video.height)
                if estimate < Self.skipMeasureBelowBytes {
                    records.append(SizeRecord(id: video.id, bytes: estimate, isExact: false))
                } else {
                    toMeasure.append(VideoToSize(id: video.id, estimate: estimate))
                }
            }
            let library = self.library
            let measuredAll = await withTaskGroup(of: (String, Int64?, Int64).self) { group -> [(String, Int64?, Int64)] in
                var out: [(String, Int64?, Int64)] = []
                var iterator = toMeasure.makeIterator()
                func addNext() {
                    guard let v = iterator.next() else { return }
                    group.addTask { (v.id, await library.videoFileSize(localIdentifier: v.id), v.estimate) }
                }
                for _ in 0..<Self.videoConcurrency { addNext() }
                while let r = await group.next() {
                    out.append(r)
                    if !Task.isCancelled { addNext() }
                }
                return out
            }
            // nil do bị hủy không phải "không đọc được": không ghi ước tính (ước tính được lưu vĩnh viễn).
            for (id, measured, estimate) in measuredAll {
                if let bytes = measured {
                    records.append(SizeRecord(id: id, bytes: bytes, isExact: true))
                } else if !Task.isCancelled {
                    records.append(SizeRecord(id: id, bytes: estimate, isExact: false))
                }
            }
            try store.saveSizes(records)
            if !records.isEmpty { indexChangedThisRun = true }
        }
    }

    // MARK: - Chuẩn bị chỉ mục (đầy đủ hoặc tăng dần)

    private enum Prepared {
        case ready(changed: Bool)
        case skipped(String)
    }

    /// Đưa chỉ mục khớp thư viện: tăng dần theo token khi chắc chắn đúng, không thì liệt kê lại toàn bộ (chỉ metadata,
    /// kết quả phân tích của ảnh không đổi được giữ). Quét nền chỉ chạy được khi đã từng liệt kê đầy đủ.
    private func prepareIndex(mode: ScanMode, auth: PHAuthorizationStatus) throws -> Prepared {
        // Lấy token TRƯỚC khi liệt kê để không sót thay đổi xảy ra trong lúc quét.
        let newTokenData = Self.archiveToken(PHPhotoLibrary.shared().currentChangeToken)
        let state = try store.scanState()
        let authCode = Int(auth.rawValue)

        if let storedData = try store.changeToken(), let stored = Self.unarchiveToken(storedData) {
            if auth == .limited {
                // Vùng Limited đổi ngoài app (Cài đặt, nhắc chọn thêm ảnh của hệ thống) không chắc có trong lịch sử thay đổi.
                Self.log.info("Liệt kê lại vì quyền Limited (rẻ: chỉ metadata)")
            } else if state.listedAuth != authCode {
                // Limited -> đủ quyền: ảnh vốn đã có nhưng trước đó app không thấy sẽ không bao giờ xuất hiện trong token cũ.
                Self.log.info("Liệt kê lại vì quyền ảnh đã đổi")
            } else {
                switch fetchChanges(since: stored) {
                case .delta(let changed, let deleted):
                    let metas = library.fetchMetas(localIdentifiers: Array(changed))
                    let visible = Set(metas.map { $0.localIdentifier })
                    // Id có thay đổi mà không đọc được và cũng không nằm trong danh sách đã xóa: bị ẩn, bị bỏ khỏi vùng
                    // Limited, hoặc PhotoKit trả thiếu tạm thời. Không đoán (xóa nhầm khỏi chỉ mục thì ảnh mất khỏi kết quả
                    // vĩnh viễn): liệt kê lại để lấy danh sách chuẩn.
                    let vanished = changed.subtracting(visible).subtracting(deleted)
                    if vanished.isEmpty {
                        let didChange = try store.applyDelta(changed: metas, deleted: Array(deleted), token: newTokenData)
                        return .ready(changed: didChange)
                    }
                    Self.log.info("Liệt kê lại vì \(vanished.count) ảnh có thay đổi nhưng không đọc được")
                case .mustRelist(let reason):
                    Self.log.info("Quét lại đầy đủ vì: \(reason, privacy: .public)")
                }
            }
        }
        if mode == .incrementalOnly && state.fullListingAt == nil {
            return .skipped(String(localized: "No full scan yet, so the background scan was skipped.", comment: "Quét nền bị bỏ qua"))
        }

        let metas = library.fetchAllMetas()
        if metas.isEmpty && mode == .incrementalOnly {
            // Quét nền mà danh sách rỗng trong khi chỉ mục đang có ảnh: nhiều khả năng PhotoKit chưa sẵn sàng
            // (máy đang khóa...). Giữ nguyên chỉ mục thay vì xóa sạch kết quả quét hàng giờ. App đang mở (.full)
            // thì danh sách rỗng là thật (người dùng xóa hết ảnh hoặc bỏ chọn hết ở Limited Access): cập nhật chỉ mục.
            let counts = try store.counts(algoVersion: config.algoVersion)
            if counts.images + counts.videos > 0 {
                return .skipped(String(localized: "The photo library returned no items, so the index was left unchanged.", comment: "Thư viện trả về rỗng, giữ nguyên chỉ mục"))
            }
        }
        let didChange = try store.applyFullListing(metas, token: newTokenData, auth: authCode)
        return .ready(changed: didChange)
    }

    private enum ChangeFetch {
        case delta(changed: Set<String>, deleted: Set<String>)
        /// Token hết hạn hoặc không đọc được thay đổi: phải liệt kê lại toàn bộ.
        case mustRelist(String)
    }

    /// TODO(Mac): kiểm chữ ký fetchPersistentChanges(since:) / changeDetails(for:) và các lỗi
    /// PHPhotosError.persistentChangeTokenExpired / .persistentChangeDetailsUnavailable.
    /// TODO(Mac): kiểm `for change in result` biên dịch được (PHPersistentChangeFetchResult theo NSFastEnumeration?);
    /// nếu không thì dùng result.enumerateChanges.
    /// Mọi lỗi đều coi là cần liệt kê lại (an toàn, chỉ tốn thời gian).
    private func fetchChanges(since token: PHPersistentChangeToken) -> ChangeFetch {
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
            return .delta(changed: changed, deleted: deleted)
        } catch {
            if let photosError = error as? PHPhotosError, photosError.code == .persistentChangeTokenExpired {
                return .mustRelist("token hết hạn")
            }
            return .mustRelist("lỗi đọc thay đổi: \(error.localizedDescription)")
        }
    }

    private static func archiveToken(_ token: PHPersistentChangeToken) -> Data? {
        try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
    }

    private static func unarchiveToken(_ data: Data) -> PHPersistentChangeToken? {
        try? NSKeyedUnarchiver.unarchivedObject(ofClass: PHPersistentChangeToken.self, from: data)
    }
}
