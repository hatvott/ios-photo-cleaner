import Foundation
import PhotoCleanerCore

enum CleanupKind: String, Sendable, CaseIterable {
    case duplicate, similar, blurry, screenshot

    var title: String {
        switch self {
        case .duplicate: return "Ảnh trùng"
        case .similar: return "Ảnh giống nhau"
        case .blurry: return "Ảnh mờ"
        case .screenshot: return "Ảnh chụp màn hình"
        }
    }
}

struct CleanupItem: Identifiable, Sendable, Hashable {
    let id: String
    /// Ảnh được đề nghị giữ trong nhóm trùng/giống.
    let isKeeper: Bool
    /// Nằm ở vùng biên ngưỡng: không bao giờ tự tick.
    let isBorderline: Bool
    let note: String
    /// Có tự tick lúc đầu hay không.
    let preselected: Bool
}

struct CleanupGroup: Identifiable, Sendable, Hashable {
    let id: String
    let kind: CleanupKind
    let items: [CleanupItem]
}

struct CleanupSection: Identifiable, Sendable {
    var id: String { kind.rawValue }
    let kind: CleanupKind
    let groups: [CleanupGroup]
    var itemCount: Int { groups.reduce(0) { $0 + $1.items.count } }
}

struct DetectionResult: Sendable {
    let sections: [CleanupSection]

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
                let isGrouping = group.kind == .duplicate || group.kind == .similar
                if items.isEmpty || (isGrouping && items.count < 2) { return nil }
                return CleanupGroup(id: group.id, kind: group.kind, items: items)
            }
            return CleanupSection(kind: section.kind, groups: groups)
        }
        return DetectionResult(sections: newSections)
    }
}

/// Nối Core + Vision + Index: dựng nhóm trùng/giống/mờ/screenshot trên chỉ mục, không đọc lại ảnh
/// (trừ khi cần tính feature print cho ảnh trong cặp ứng viên).
final class DetectionService: @unchecked Sendable {
    private let store: IndexStore
    private let featurePrints: FeaturePrintService
    private let thresholds: Thresholds

    init(store: IndexStore, featurePrints: FeaturePrintService, thresholds: Thresholds) {
        self.store = store
        self.featurePrints = featurePrints
        self.thresholds = thresholds
    }

    func detect() async throws -> DetectionResult {
        let t = thresholds
        let rows = try store.fetchIndexed(algoVersion: t.algorithmVersion)

        let items: [GroupItem] = rows.compactMap { row in
            guard let hash = row.phash else { return nil }
            return GroupItem(
                id: row.id, hash: hash, date: row.creationDate,
                pixelWidth: row.pixelWidth, pixelHeight: row.pixelHeight,
                sharpness: row.blurScore ?? 0
            )
        }

        // 1. Trùng: hash lọc ứng viên, feature print xác nhận.
        let duplicateCandidates = DuplicateGrouper.candidateIds(items: items, maxHamming: t.phashCandidateMaxHamming)
        await featurePrints.prepare(ids: Array(duplicateCandidates))
        let duplicateGroups = DuplicateGrouper.group(
            items: items,
            maxHamming: t.phashCandidateMaxHamming,
            maxDistance: t.duplicateMaxDistance,
            distance: { [featurePrints] a, b in featurePrints.distance(a, b) }
        )
        let inDuplicates = Set(duplicateGroups.flatMap { $0.allIds })

        // 2. Giống: cửa sổ thời gian, bỏ ảnh đã thuộc nhóm trùng.
        let similarCandidates = SimilarGrouper.candidateIds(
            items: items, windowSeconds: t.similarWindowSeconds, excluding: inDuplicates
        )
        await featurePrints.prepare(ids: Array(similarCandidates))
        let similarGroups = SimilarGrouper.group(
            items: items,
            windowSeconds: t.similarWindowSeconds,
            maxDistance: t.similarMaxDistance,
            excluding: inDuplicates,
            distance: { [featurePrints] a, b in featurePrints.distance(a, b) }
        )
        featurePrints.clearMemoryCache()

        let keeperIds = Set(duplicateGroups.map { $0.keeperId } + similarGroups.map { $0.keeperId })

        // 3. Mờ và screenshot: truy vấn theo cột đã lưu.
        let blurry = rows
            .filter { row in
                guard !row.isScreenshot, let score = row.blurScore, let contrast = row.contrast else { return false }
                return score < t.blurCandidateBelow && contrast >= t.minContrast
            }
            .sorted { ($0.blurScore ?? 0) < ($1.blurScore ?? 0) }
        let screenshots = rows
            .filter { $0.isScreenshot }
            .sorted { ($0.creationDate ?? .distantPast) > ($1.creationDate ?? .distantPast) }

        let blurryItems = blurry.map { row -> CleanupItem in
            let score = row.blurScore ?? 0
            let borderline = score >= t.blurAutoSelectBelow
            return CleanupItem(
                id: row.id, isKeeper: false, isBorderline: borderline,
                note: String(format: "Độ nét %.0f%@", score, borderline ? " (vùng biên)" : ""),
                preselected: t.autoSelect.blurry && !borderline && !keeperIds.contains(row.id)
            )
        }
        let screenshotItems = screenshots.map { row in
            CleanupItem(
                id: row.id, isKeeper: false, isBorderline: false, note: "Ảnh chụp màn hình",
                preselected: t.autoSelect.screenshot && !keeperIds.contains(row.id)
            )
        }

        var sections: [CleanupSection] = [
            CleanupSection(
                kind: .duplicate,
                groups: duplicateGroups.map { Self.makeGroup($0, kind: .duplicate, t: t) }
            ),
            CleanupSection(
                kind: .similar,
                groups: similarGroups.map { Self.makeGroup($0, kind: .similar, t: t) }
            )
        ]
        sections.append(CleanupSection(
            kind: .blurry,
            groups: blurryItems.isEmpty ? [] : [CleanupGroup(id: "blurry", kind: .blurry, items: blurryItems)]
        ))
        sections.append(CleanupSection(
            kind: .screenshot,
            groups: screenshotItems.isEmpty
                ? [] : [CleanupGroup(id: "screenshot", kind: .screenshot, items: screenshotItems)]
        ))
        return DetectionResult(sections: sections)
    }

    private static func makeGroup(_ group: PhotoGroup, kind: CleanupKind, t: Thresholds) -> CleanupGroup {
        let autoTick = kind == .duplicate ? t.autoSelect.duplicate : t.autoSelect.similar
        // Vượt mức này (nhưng vẫn trong ngưỡng nhóm) là vùng biên.
        let limit = kind == .duplicate ? t.duplicateAutoSelectMaxDistance : t.similarMaxDistance
        var items: [CleanupItem] = []
        // Thành viên đã xác nhận gần ảnh đại diện; ảnh đại diện không có khoảng cách riêng.
        let distanceById = Dictionary(uniqueKeysWithValues: group.members.map { ($0.id, $0.distance) })
        for id in group.allIds {
            let isKeeper = id == group.keeperId
            let distance = distanceById[id]
            let borderline = !isKeeper && (distance ?? 0) > limit
            let note: String
            if isKeeper {
                note = "Nên giữ"
            } else if let distance {
                note = String(format: "Khoảng cách %.2f%@", distance, borderline ? " (vùng biên)" : "")
            } else {
                note = "Ảnh đại diện"
            }
            items.append(CleanupItem(
                id: id, isKeeper: isKeeper, isBorderline: borderline, note: note,
                preselected: autoTick && !isKeeper && !borderline
            ))
        }
        // Ảnh nên giữ lên đầu.
        items.sort { a, b in a.isKeeper && !b.isKeeper }
        return CleanupGroup(id: "\(kind.rawValue)-\(group.representativeId)", kind: kind, items: items)
    }
}
