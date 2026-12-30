import Foundation
import Photos
import PhotoCleanerCore

/// Loại mục trong kết quả. Thứ tự `allCases` là thứ tự hiển thị gợi ý.
/// `screenshot` chỉ gồm ảnh chụp màn hình CÒN MỚI (chưa quá `oldScreenshotDays`); ảnh cũ nằm ở `oldScreenshot`.
/// Hai loại này không giao nhau nên cộng dung lượng không bị đếm đôi.
enum CleanupKind: String, Sendable, CaseIterable {
    case duplicate, similar, blurry, screenshot, oldScreenshot, largeVideo

    /// Tên loại đã dịch (key tiếng Anh trong Localizable.xcstrings).
    var title: String {
        switch self {
        case .duplicate: return String(localized: "Duplicate photos", comment: "Tên loại: ảnh trùng")
        case .similar: return String(localized: "Similar photos", comment: "Tên loại: ảnh giống nhau")
        case .blurry: return String(localized: "Blurry photos", comment: "Tên loại: ảnh mờ")
        case .screenshot: return String(localized: "Screenshots", comment: "Tên loại: ảnh chụp màn hình")
        case .oldScreenshot: return String(localized: "Old screenshots", comment: "Tên loại: ảnh chụp màn hình cũ")
        case .largeVideo: return String(localized: "Large videos", comment: "Tên loại: video lớn")
        }
    }

    /// Loại có ảnh giữ lại (nhóm trùng/giống): dung lượng giải phóng không tính ảnh giữ.
    var isGrouped: Bool { self == .duplicate || self == .similar }
}

/// Một ảnh/video trong kết quả. Dung lượng ở đây là giá trị lúc dựng kết quả; số mới nhất lấy qua
/// `AppViewModel.sizeInfo(for:)` (có thể đã được tinh chỉnh từ ước tính thành số đúng).
struct CleanupItem: Identifiable, Sendable, Hashable {
    let id: String
    let kind: CleanupKind
    /// Ảnh được đề nghị giữ trong nhóm trùng/giống.
    let isKeeper: Bool
    /// Vì sao giữ ảnh này (chỉ khi `isKeeper`): yêu thích > độ phân giải > nét > mới hơn > dung lượng.
    let keeperReason: KeeperReason?
    /// Cần người dùng xem kỹ (sát ngưỡng, xoay, viền cắt, dung lượng ước tính): không bao giờ tự tick.
    let isBorderline: Bool
    let reason: DecisionReason
    /// Khoảng cách (nhóm trùng/giống), điểm nét (mờ), số ngày tuổi (chụp màn hình), byte (video).
    let score: Double?
    /// Có tự tick lúc đầu hay không.
    let preselected: Bool
    let byteSize: Int64
    let sizeIsEstimated: Bool
    let creationDate: Date?
    let pixelWidth: Int
    let pixelHeight: Int
    /// Giây, chỉ có với video.
    let duration: Double?
    let isFavorite: Bool
}

extension CleanupItem {
    /// Bản sao đổi vai trò giữ/không giữ (người dùng chọn lại ảnh giữ). Ảnh bị hạ vai không tự tick.
    func settingKeeper(_ keeper: Bool) -> CleanupItem {
        CleanupItem(
            id: id, kind: kind, isKeeper: keeper, keeperReason: nil, isBorderline: isBorderline,
            reason: keeper ? .keeper : .autoSelectOff, score: score, preselected: false,
            byteSize: byteSize, sizeIsEstimated: sizeIsEstimated, creationDate: creationDate,
            pixelWidth: pixelWidth, pixelHeight: pixelHeight, duration: duration, isFavorite: isFavorite
        )
    }
}

struct CleanupGroup: Identifiable, Sendable, Hashable {
    let id: String
    let kind: CleanupKind
    let items: [CleanupItem]

    /// Dung lượng có thể giải phóng nếu xóa mọi ảnh trừ ảnh giữ.
    var reclaimableBytes: Int64 { items.filter { !$0.isKeeper }.reduce(0) { $0 + $1.byteSize } }
    var reclaimableIsEstimated: Bool { items.contains { !$0.isKeeper && $0.sizeIsEstimated } }
}

struct CleanupSection: Identifiable, Sendable {
    var id: String { kind.rawValue }
    let kind: CleanupKind
    let groups: [CleanupGroup]
    var groupCount: Int { groups.count }
    var itemCount: Int { groups.reduce(0) { $0 + $1.items.count } }
    var reclaimableBytes: Int64 { groups.reduce(0) { $0 + $1.reclaimableBytes } }
    var reclaimableIsEstimated: Bool { groups.contains { $0.reclaimableIsEstimated } }
}

struct DetectionResult: Sendable {
    let sections: [CleanupSection]
    let generatedAt: Date

    init(sections: [CleanupSection], generatedAt: Date = Date()) {
        self.sections = sections
        self.generatedAt = generatedAt
    }

    var preselectedIds: Set<String> {
        var ids = Set<String>()
        for section in sections {
            for group in section.groups {
                for item in group.items where item.preselected { ids.insert(item.id) }
            }
        }
        return ids
    }

    /// Bỏ các ảnh đã xóa; nhóm trùng/giống còn dưới 2 ảnh thì bỏ cả nhóm.
    func removing(ids: Set<String>) -> DetectionResult {
        let newSections = sections.map { section -> CleanupSection in
            let groups = section.groups.compactMap { group -> CleanupGroup? in
                let items = group.items.filter { !ids.contains($0.id) }
                if items.isEmpty || (group.kind.isGrouped && items.count < 2) { return nil }
                // Ảnh giữ đã bị xóa: phần còn lại không còn "ảnh giữ" nên không thể tick xóa tiếp mà không mất bản cuối.
                if group.kind.isGrouped && !items.contains(where: { $0.isKeeper }) { return nil }
                return CleanupGroup(id: group.id, kind: group.kind, items: items)
            }
            return CleanupSection(kind: section.kind, groups: groups)
        }
        return DetectionResult(sections: newSections, generatedAt: generatedAt)
    }
}

/// Giá trị người dùng chỉnh trong Cài đặt, ghi đè lên `thresholds.json`. Nil = giữ giá trị trong file.
/// Ngưỡng video vẫn bị kẹp sàn 25 MiB (`Thresholds.effectiveLargeVideoMinBytes`).
struct DetectionOverrides: Sendable, Equatable {
    var largeVideoMinBytes: Int64?
    var oldScreenshotDays: Double?

    func applied(to base: Thresholds) -> Thresholds {
        var t = base
        if let largeVideoMinBytes { t.largeVideoMinBytes = largeVideoMinBytes }
        if let oldScreenshotDays, oldScreenshotDays > 0 { t.oldScreenshotDays = oldScreenshotDays }
        return t
    }
}

/// Nối Core + Vision + Index: dựng nhóm trùng/giống/mờ/chụp màn hình/video lớn trên chỉ mục, không đọc lại ảnh
/// (trừ khi cần tính feature print cho ảnh trong cặp ứng viên). Mọi quyết định tự tick đi qua `SelectionPolicy` (Core).
final class DetectionService: @unchecked Sendable {
    /// Dự phòng khi feature print không phân biệt được ảnh trên máy (`FeaturePrintService.isUsable` sai, vd Simulator):
    /// chỉ dùng pHash. Ngưỡng đo bằng bản Python trên bộ tổng hợp 07/12/2026 (không đại diện ảnh thật):
    /// trùng Hamming ≤ 6: P 0,988 / R 0,854 (cặp lẫn vào gần hết là ảnh chụp liên tiếp); giống ≤ 15 trong cửa sổ
    /// thời gian: bắt 30/30 cặp. Ở chế độ này không tự tick xóa ảnh trùng, không so ảnh xoay.
    static let hashOnlyDuplicateMaxHamming = 6
    static let hashOnlySimilarMaxHamming = 15
    /// Chế độ chỉ pHash: ảnh gần như một màu (độ lệch chuẩn xám < mức này, thang 128x128) cho pHash gần như ngẫu nhiên
    /// nhưng giống nhau giữa mọi ảnh phẳng (bit theo dấu nhiễu số học), nên không được dùng để kết luận trùng/giống.
    static let hashOnlyMinContrast = 2.0

    private let store: IndexStore
    private let featurePrints: FeaturePrintService
    private let thresholds: Thresholds
    private let quality: QualityService?
    /// Premium: chấm chất lượng để chọn ảnh giữ. Tắt thì dùng luật cơ bản (yêu thích, dung lượng, ngày).
    var qualityEnabled = true

    init(store: IndexStore, featurePrints: FeaturePrintService, thresholds: Thresholds, quality: QualityService? = nil) {
        self.store = store
        self.featurePrints = featurePrints
        self.quality = quality
        self.thresholds = thresholds
    }

    /// `applyQuality: false` bỏ bước chấm mặt/mắt để nhóm hiện ngay bằng luật giữ ảnh cơ bản; chấm sau ở luồng nền (`detect` lần 2 với true).
    /// Ảnh trong `ids` đã được người dùng chỉnh sửa (cờ PhotoKit hasAdjustments, không đọc ảnh nên nhanh).
    static func editedIdentifiers(in ids: [String]) -> Set<String> {
        guard !ids.isEmpty else { return [] }
        var out = Set<String>()
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { a, _, _ in
            if a.hasAdjustments { out.insert(a.localIdentifier) }
        }
        return out
    }

    func detect(now: Date = Date(), overrides: DetectionOverrides = DetectionOverrides(), applyQuality: Bool = true) async throws -> DetectionResult {
        let t = overrides.applied(to: thresholds)
        let policy = t.selectionPolicy
        let rows = try store.fetchIndexedImages(algoVersion: t.algorithmVersion)
        let videoRows = try store.fetchVideos()
        let byId = Dictionary(rows.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let favorites = Set(rows.filter { $0.isFavorite }.map { $0.id })

        // Mỗi id đúng 1 lần: id lặp làm 1 ảnh vào nhóm 2 lần hoặc tự "trùng" với chính nó.
        var seenIds = Set<String>()
        let items: [GroupItem] = rows.compactMap { row in
            guard let hash = row.phash, seenIds.insert(row.id).inserted else { return nil }
            return GroupItem(
                id: row.id, hash: hash, date: row.creationDate,
                pixelWidth: row.pixelWidth, pixelHeight: row.pixelHeight,
                sharpness: row.blurScore ?? 0,
                byteSize: Self.size(of: row).bytes,
                isFavorite: row.isFavorite,
                rotatedHashes: t.matchRotations ? row.rotatedHashes : [],
                cropHash: t.matchCroppedBorders ? row.cropHash : nil
            )
        }
        let itemById = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        // Âm = tắt biến thể.
        let variantMax = (t.matchRotations || t.matchCroppedBorders) ? t.phashVariantMaxHamming : -1

        // Feature print dùng được không (kiểm một lần bằng ảnh tự vẽ); không thì chỉ dùng pHash.
        let useFeaturePrints = FeaturePrintService.isUsable
        // Khoảng cách dự phòng theo pHash, quy về thang ngưỡng: h = ngưỡng Hamming <=> d = maxDistance.
        func hashDistance(_ a: String, _ b: String, maxHamming: Int, maxDistance: Float) -> Float? {
            guard let ha = itemById[a]?.hash, let hb = itemById[b]?.hash,
                  (byId[a]?.contrast ?? 0) >= Self.hashOnlyMinContrast,
                  (byId[b]?.contrast ?? 0) >= Self.hashOnlyMinContrast else { return nil }
            let h = PerceptualHash.hamming(ha, hb)
            let d = Float(h) * maxDistance / Float(max(1, maxHamming))
            // Biên đúng theo số nguyên, không phụ thuộc sai số làm tròn Float: Hamming == ngưỡng thì d == maxDistance.
            return h <= maxHamming ? min(d, maxDistance) : max(d, maxDistance.nextUp)
        }

        // 1. Trùng: hash (chịu xoay, viền cắt) lọc ứng viên, feature print xác nhận.
        try Task.checkCancellation()
        let candidates = DuplicateGrouper.candidates(
            items: items, maxHamming: t.phashCandidateMaxHamming, variantMaxHamming: variantMax
        )
        let prepareStart = ProcessInfo.processInfo.systemUptime
        if useFeaturePrints {
            await featurePrints.prepare(ids: Array(candidates.ids))
            await featurePrints.prepareRotated(candidates.rotatedRequests)
        }
        var prepareSeconds = ProcessInfo.processInfo.systemUptime - prepareStart
        try Task.checkCancellation()
        #if DEBUG
        let dupStats = DistanceStats()
        let similarStats = DistanceStats()
        #endif
        var duplicateGroups = DuplicateGrouper.group(
            items: items,
            maxHamming: t.phashCandidateMaxHamming,
            variantMaxHamming: variantMax,
            maxDistance: t.duplicateMaxDistance,
            distance: { [featurePrints] a, b, turns in
                let d: Float?
                if useFeaturePrints {
                    d = featurePrints.distance(a, b, quarterTurnsOfB: turns)
                } else {
                    d = turns == 0 ? hashDistance(
                        a, b, maxHamming: Self.hashOnlyDuplicateMaxHamming, maxDistance: t.duplicateMaxDistance
                    ) : nil
                }
                #if DEBUG
                dupStats.add(d)
                #endif
                return d
            }
        )
        let inDuplicates = Set(duplicateGroups.flatMap { $0.allIds })

        // 2. Giống: cửa sổ thời gian, bỏ ảnh đã thuộc nhóm trùng.
        let similarCandidates = SimilarGrouper.candidateIds(
            items: items, windowSeconds: t.similarWindowSeconds, excluding: inDuplicates
        )
        let prepareStart2 = ProcessInfo.processInfo.systemUptime
        if useFeaturePrints {
            await featurePrints.prepare(ids: Array(similarCandidates))
        }
        prepareSeconds += ProcessInfo.processInfo.systemUptime - prepareStart2
        ScanMetrics.shared.setFeaturePrint(seconds: prepareSeconds)
        try Task.checkCancellation()
        var similarGroups = SimilarGrouper.group(
            items: items,
            windowSeconds: t.similarWindowSeconds,
            maxDistance: t.similarMaxDistance,
            excluding: inDuplicates,
            distance: { [featurePrints] a, b in
                let d = useFeaturePrints
                    ? featurePrints.distance(a, b)
                    : hashDistance(a, b, maxHamming: Self.hashOnlySimilarMaxHamming, maxDistance: t.similarMaxDistance)
                #if DEBUG
                similarStats.add(d)
                #endif
                return d
            }
        )
        #if DEBUG
        if SmokePairDump.isEnabled {
            SmokePairDump.write(vectors: featurePrints.debugVectors(), revision: FeaturePrintService.revision)
        }
        #endif
        featurePrints.clearMemoryCache()
        #if DEBUG
        let dates = items.compactMap { $0.date }
        let span = (dates.max() ?? Date()).timeIntervalSince(dates.min() ?? Date())
        NSLog("SMOKE nhom anh=%d co_ngay=%d khoang_ngay=%.0fs revision=%d che_do=%@",
              items.count, dates.count, span, FeaturePrintService.revision,
              useFeaturePrints ? "featureprint" : "chi_phash")
        NSLog("SMOKE nhom trung ung_vien=%d xoay=%d %@ -> nhom=%d (nguong %.2f)",
              candidates.ids.count, candidates.rotatedRequests.count, dupStats.summary(),
              duplicateGroups.count, t.duplicateMaxDistance)
        NSLog("SMOKE nhom giong ung_vien=%d %@ -> nhom=%d (nguong %.2f, cua_so %.0fs)",
              similarCandidates.count, similarStats.summary(), similarGroups.count,
              t.similarMaxDistance, t.similarWindowSeconds)
        if SmokePairDump.isEnabled {
            SmokePairDump.logGroups(duplicate: duplicateGroups, similar: similarGroups)
        }
        #endif

        var qualityReasons: [String: KeeperReason] = [:]
        // Chọn lại ảnh giữ theo chất lượng (mặt, mắt mở, nét); yêu thích luôn giữ, chênh nhỏ giữ luật cơ bản.
        if applyQuality, qualityEnabled, let quality {
            let memberIds = (duplicateGroups + similarGroups).flatMap { $0.allIds }
            let sharp = Dictionary(items.map { ($0.id, $0.sharpness) }, uniquingKeysWith: { f, _ in f })
            let qualityStart = ProcessInfo.processInfo.systemUptime
            let signals = await quality.signals(ids: memberIds, sharpness: sharp, blurLimit: t.blurCandidateBelow)
            ScanMetrics.shared.setQuality(seconds: ProcessInfo.processInfo.systemUptime - qualityStart)
            let scores = signals.compactMapValues { QualityScore.combined($0) }
            let edited = Self.editedIdentifiers(in: memberIds)
            func rekey(_ groups: [PhotoGroup]) -> [PhotoGroup] {
                groups.map { g in
                    let r = g.rekeyed(favorites: favorites, edited: edited, scores: scores)
                    if r.keeperId != g.keeperId, let new = signals[r.keeperId], let old = signals[g.keeperId] {
                        switch QualityScore.reason(new, over: old) {
                        case .eyesOpen: qualityReasons[r.keeperId] = .eyesOpen
                        case .sharpness: qualityReasons[r.keeperId] = .sharpness
                        default: qualityReasons[r.keeperId] = .betterShot
                        }
                    } else if r.keeperId != g.keeperId { qualityReasons[r.keeperId] = .betterShot }
                    return r
                }
            }
            duplicateGroups = rekey(duplicateGroups)
            similarGroups = rekey(similarGroups)
        }

        let keeperIds = Set(duplicateGroups.map { $0.keeperId } + similarGroups.map { $0.keeperId })

        func makeGroups(_ groups: [PhotoGroup], kind: CleanupKind) -> [CleanupGroup] {
            let maxDistance = kind == .duplicate ? t.duplicateMaxDistance : t.similarMaxDistance
            // Chế độ chỉ pHash: không tự tick (chưa có bước xác nhận bằng nội dung ảnh).
            let autoSelect = useFeaturePrints && (kind == .duplicate ? t.autoSelect.duplicate : t.autoSelect.similar)
            return groups.map { group in
                let decisions = policy.decideGroup(
                    group, maxDistance: maxDistance, favorites: favorites, autoSelect: autoSelect
                )
                let keeperItem = itemById[group.keeperId]
                let others = group.allIds.filter { $0 != group.keeperId }.compactMap { itemById[$0] }
                let keeperWhy = qualityReasons[group.keeperId] ?? keeperItem?.keeperReason(against: others)
                let cleanup = decisions.compactMap { d -> CleanupItem? in
                    guard let row = byId[d.id] else { return nil }
                    return Self.makeItem(row, kind: kind, decision: d, keeperReason: d.isKeeper ? keeperWhy : nil, now: now)
                }
                return CleanupGroup(id: "\(kind.rawValue)-\(group.representativeId)", kind: kind, items: cleanup)
            }
            .sorted { $0.reclaimableBytes > $1.reclaimableBytes }
        }

        // 3. Mờ: điểm trên ảnh chuẩn 128x128; chọn theo SelectionPolicy.
        let blurryRows = rows
            .filter { row in
                guard !row.isScreenshot, let score = row.blurScore, let contrast = row.contrast else { return false }
                return BlurRule.isBlurryCandidate(
                    score: score, contrast: contrast, limit: t.blurCandidateBelow, minContrast: t.minContrast
                )
            }
            .sorted { ($0.blurScore ?? 0) < ($1.blurScore ?? 0) }
        let blurryItems = blurryRows.map { row -> CleanupItem in
            let d = policy.decideScalar(
                id: row.id, value: row.blurScore ?? 0, limit: t.blurCandidateBelow, direction: .atMost,
                isFavorite: row.isFavorite, protectedAsKeeper: keeperIds.contains(row.id),
                autoSelect: t.autoSelect.blurry
            )
            return Self.makeItem(row, kind: .blurry, decision: d, keeperReason: nil, now: now)
        }

        // 4. Chụp màn hình: mới và cũ tách riêng. 5. Video lớn.
        let (recentItems, oldItems) = Self.screenshotItems(
            rows.filter { $0.isScreenshot }, keeperIds: keeperIds, t: t, policy: policy, now: now
        )
        let largeVideos = Self.largeVideoItems(videoRows, t: t, policy: policy, now: now)

        func single(_ id: String, _ kind: CleanupKind, _ list: [CleanupItem]) -> [CleanupGroup] {
            list.isEmpty ? [] : [CleanupGroup(id: id, kind: kind, items: list)]
        }

        return DetectionResult(sections: [
            CleanupSection(kind: .duplicate, groups: makeGroups(duplicateGroups, kind: .duplicate)),
            CleanupSection(kind: .similar, groups: makeGroups(similarGroups, kind: .similar)),
            CleanupSection(kind: .blurry, groups: single("blurry", .blurry, blurryItems)),
            CleanupSection(kind: .screenshot, groups: single("screenshot", .screenshot, recentItems)),
            CleanupSection(kind: .oldScreenshot, groups: single("oldScreenshot", .oldScreenshot, oldItems)),
            CleanupSection(kind: .largeVideo, groups: single("largeVideo", .largeVideo, largeVideos))
        ], generatedAt: now)
    }

    // MARK: - Nội bộ

    /// Hai nhóm chỉ cần metadata (chụp màn hình, video lớn): dựng ngay sau bước liệt kê, khi pha quét ảnh còn chạy.
    /// Ảnh chụp màn hình lấy theo cờ PhotoKit nên không cần đã phân tích; chưa có nhóm trùng/giống nên chưa có ảnh "giữ" cần bảo vệ
    /// (kết quả đầy đủ dựng lại sau khi quét xong). Video chưa đo dung lượng thì dùng ước tính (không tự chọn).
    func detectMetadataOnly(now: Date = Date(), overrides: DetectionOverrides = DetectionOverrides()) throws -> DetectionResult {
        let t = overrides.applied(to: thresholds)
        let policy = t.selectionPolicy
        let (recentItems, oldItems) = Self.screenshotItems(
            try store.fetchScreenshots(), keeperIds: [], t: t, policy: policy, now: now
        )
        let largeVideos = Self.largeVideoItems(try store.fetchVideos(), t: t, policy: policy, now: now)
        func single(_ id: String, _ kind: CleanupKind, _ list: [CleanupItem]) -> [CleanupGroup] {
            list.isEmpty ? [] : [CleanupGroup(id: id, kind: kind, items: list)]
        }
        return DetectionResult(sections: [
            CleanupSection(kind: .screenshot, groups: single("screenshot", .screenshot, recentItems)),
            CleanupSection(kind: .oldScreenshot, groups: single("oldScreenshot", .oldScreenshot, oldItems)),
            CleanupSection(kind: .largeVideo, groups: single("largeVideo", .largeVideo, largeVideos))
        ], generatedAt: now)
    }

    private static func screenshotItems(
        _ screenshots: [IndexedAsset], keeperIds: Set<String>, t: Thresholds, policy: SelectionPolicy, now: Date
    ) -> (recent: [CleanupItem], old: [CleanupItem]) {
        var recentItems: [CleanupItem] = []
        var oldItems: [CleanupItem] = []
        for row in screenshots.sorted(by: { ($0.creationDate ?? .distantPast) < ($1.creationDate ?? .distantPast) }) {
            let age = ScreenshotRule.ageDays(of: row.creationDate, now: now) ?? 0
            let protectedKeeper = keeperIds.contains(row.id)
            if ScreenshotRule.isOld(date: row.creationDate, now: now, olderThanDays: t.oldScreenshotDays) {
                let d = policy.decideScalar(
                    id: row.id, value: age, limit: t.oldScreenshotDays, direction: .atLeast,
                    isFavorite: row.isFavorite, protectedAsKeeper: protectedKeeper,
                    autoSelect: t.autoSelect.oldScreenshot
                )
                oldItems.append(makeItem(row, kind: .oldScreenshot, decision: d, keeperReason: nil, now: now))
            } else {
                // Không có ngưỡng để so (limit 0 nên không bao giờ "sát ngưỡng"): chỉ theo autoSelect.screenshot.
                let d = policy.decideScalar(
                    id: row.id, value: age, limit: 0, direction: .atLeast,
                    isFavorite: row.isFavorite, protectedAsKeeper: protectedKeeper,
                    autoSelect: t.autoSelect.screenshot
                )
                recentItems.append(makeItem(row, kind: .screenshot, decision: d, keeperReason: nil, now: now))
            }
        }
        recentItems.reverse() // mới nhất trước; ảnh cũ: cũ nhất trước (đã đúng thứ tự)
        return (recentItems, oldItems)
    }

    private static func largeVideoItems(
        _ videoRows: [IndexedAsset], t: Thresholds, policy: SelectionPolicy, now: Date
    ) -> [CleanupItem] {
        let minBytes = t.effectiveLargeVideoMinBytes
        return videoRows
            .map { row -> (IndexedAsset, Int64, Bool) in
                let s = size(of: row)
                return (row, s.bytes, s.isExact)
            }
            .filter { LargeVideoRule.isLarge(bytes: $0.1, minBytes: minBytes) }
            .sorted { $0.1 > $1.1 }
            .map { entry -> CleanupItem in
                let d = policy.decideScalar(
                    id: entry.0.id, value: Double(entry.1), limit: Double(minBytes), direction: .atLeast,
                    isFavorite: entry.0.isFavorite, valueIsEstimate: !entry.2, autoSelect: t.autoSelect.largeVideo
                )
                return makeItem(entry.0, kind: .largeVideo, decision: d, keeperReason: nil, now: now)
            }
    }

    /// Dung lượng đã lưu nếu có, không thì ước tính theo kích thước pixel (ảnh) hoặc thời lượng (video).
    private static func size(of row: IndexedAsset) -> (bytes: Int64, isExact: Bool) {
        if let bytes = row.byteSize { return (bytes, row.sizeIsExact) }
        switch row.kind {
        case .image:
            return (SizeEstimator.imageBytes(pixelWidth: row.pixelWidth, pixelHeight: row.pixelHeight), false)
        case .video:
            return (SizeEstimator.videoBytes(
                duration: row.duration ?? 0, pixelWidth: row.pixelWidth, pixelHeight: row.pixelHeight
            ), false)
        }
    }

    private static func makeItem(
        _ row: IndexedAsset, kind: CleanupKind, decision d: MemberDecision, keeperReason: KeeperReason?, now: Date
    ) -> CleanupItem {
        let s = size(of: row)
        return CleanupItem(
            id: row.id, kind: kind, isKeeper: d.isKeeper, keeperReason: keeperReason,
            isBorderline: d.isBorderline, reason: d.reason,
            score: d.score, preselected: d.preselected,
            byteSize: s.bytes, sizeIsEstimated: !s.isExact,
            creationDate: row.creationDate, pixelWidth: row.pixelWidth, pixelHeight: row.pixelHeight,
            duration: row.duration, isFavorite: row.isFavorite
        )
    }
}

#if DEBUG
/// Thống kê khoảng cách đã tính khi dựng nhóm (chỉ bản DEBUG, để chẩn đoán ngưỡng trên Simulator).
private final class DistanceStats: @unchecked Sendable {
    private var values: [Float] = []
    private var missing = 0

    func add(_ d: Float?) {
        if let d { values.append(d) } else { missing += 1 }
    }

    func summary() -> String {
        guard !values.isEmpty else { return "cap=0 thieu_fp=\(missing)" }
        let v = values.sorted()
        func q(_ p: Double) -> Float { v[min(v.count - 1, Int(Double(v.count - 1) * p))] }
        return String(format: "cap=%d thieu_fp=%d min=%.3f p10=%.3f p50=%.3f p90=%.3f max=%.3f",
                      v.count, missing, v[0], q(0.1), q(0.5), q(0.9), v[v.count - 1])
    }
}
#endif
