import Foundation

/// Nhóm ảnh giống nhau (chụp liên tiếp): cửa sổ thời gian so với ảnh đại diện + closure khoảng cách.
/// Ảnh đại diện là ảnh sớm nhất chưa vào nhóm; thành viên phải nằm trong `windowSeconds` kể từ ảnh đại diện
/// (không bắc cầu theo thời gian) và qua xác nhận khoảng cách. Ảnh giữ chọn theo `isBetterKeeper`.
/// Ảnh không có ngày bị bỏ qua.
public enum SimilarGrouper {
    public static let defaultWindowSeconds: Double = 120

    private static func timeSorted(_ items: [GroupItem], excluding: Set<String>) -> [(item: GroupItem, time: Double)] {
        var out: [(item: GroupItem, time: Double)] = []
        for item in items where !excluding.contains(item.id) {
            if let d = item.date { out.append((item, d.timeIntervalSince1970)) }
        }
        out.sort { a, b in
            if a.time != b.time { return a.time < b.time }
            return a.item.id < b.item.id
        }
        return out
    }

    /// Ảnh có ảnh kề (theo thời gian) trong cửa sổ. Mọi cặp trong cửa sổ đều gồm ảnh thuộc tập này.
    public static func candidateIds(
        items: [GroupItem],
        windowSeconds: Double = defaultWindowSeconds,
        excluding: Set<String> = []
    ) -> Set<String> {
        let sorted = timeSorted(items, excluding: excluding)
        guard sorted.count > 1 else { return [] }
        var ids = Set<String>()
        for i in 0..<(sorted.count - 1) where sorted[i + 1].time - sorted[i].time <= windowSeconds {
            ids.insert(sorted[i].item.id)
            ids.insert(sorted[i + 1].item.id)
        }
        return ids
    }

    /// Số ảnh tối đa mỗi nhóm (như Android) và số ảnh tối đa xét cho mỗi ảnh đại diện. Chặn trường hợp nhiều ảnh
    /// cùng dấu thời gian (ảnh nhập từ nơi khác) làm so cặp thành O(n^2) và nhóm vài nghìn ảnh.
    public static let defaultMaxGroupSize = 200
    public static let defaultMaxScanPerRepresentative = 2000

    /// Thành viên phải gần ảnh đại diện VÀ (khi ảnh giữ khác ảnh đại diện) gần cả ảnh giữ: tick xóa một thành viên
    /// chỉ an toàn nếu ảnh còn lại (ảnh giữ) đã được xác nhận giống nó, không chỉ giống ảnh đại diện (sẽ cũng bị xóa).
    public static func group(
        items: [GroupItem],
        windowSeconds: Double = defaultWindowSeconds,
        maxDistance: Float,
        excluding: Set<String> = [],
        maxGroupSize: Int = defaultMaxGroupSize,
        maxScanPerRepresentative: Int = defaultMaxScanPerRepresentative,
        distance: DistanceProvider
    ) -> [PhotoGroup] {
        let sorted = timeSorted(items, excluding: excluding)
        let n = sorted.count
        guard n > 1 else { return [] }
        let maxMembers = max(1, maxGroupSize - 1)
        let maxScan = max(1, maxScanPerRepresentative)
        var assigned = [Bool](repeating: false, count: n)
        var groups: [PhotoGroup] = []

        for i in 0..<(n - 1) {
            if assigned[i] { continue }
            let rep = sorted[i]
            var members: [GroupMember] = []
            var memberIndexes: [Int] = []
            var j = i + 1
            var scanned = 0
            while j < n, sorted[j].time - rep.time <= windowSeconds, scanned < maxScan, members.count < maxMembers {
                scanned += 1
                if !assigned[j], sorted[j].item.id != rep.item.id,
                   let d = distance(rep.item.id, sorted[j].item.id),
                   d <= maxDistance {
                    members.append(GroupMember(
                        id: sorted[j].item.id,
                        hamming: PerceptualHash.hamming(rep.item.hash, sorted[j].item.hash),
                        distance: d
                    ))
                    memberIndexes.append(j)
                    assigned[j] = true
                }
                j += 1
            }
            if members.isEmpty { continue }

            var keeperPos = -1 // -1 = ảnh đại diện
            var keeper = rep.item
            for (pos, idx) in memberIndexes.enumerated() where sorted[idx].item.isBetterKeeper(than: keeper) {
                keeper = sorted[idx].item
                keeperPos = pos
            }
            if keeperPos >= 0 {
                // Xác nhận từng thành viên khác với chính ảnh giữ; không qua thì thả ra (có thể vào nhóm sau).
                var confirmed: [GroupMember] = []
                for (pos, m) in members.enumerated() {
                    if pos == keeperPos { confirmed.append(m); continue }
                    if let d = distance(keeper.id, m.id), d <= maxDistance {
                        confirmed.append(GroupMember(
                            id: m.id, hamming: m.hamming, distance: max(m.distance, d)
                        ))
                    } else {
                        assigned[memberIndexes[pos]] = false
                    }
                }
                members = confirmed
            }
            assigned[i] = true
            groups.append(PhotoGroup(
                representativeId: rep.item.id,
                keeperId: keeper.id,
                members: members
            ))
        }
        return groups
    }
}
