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

    public static func group(
        items: [GroupItem],
        windowSeconds: Double = defaultWindowSeconds,
        maxDistance: Float,
        excluding: Set<String> = [],
        distance: DistanceProvider
    ) -> [PhotoGroup] {
        let sorted = timeSorted(items, excluding: excluding)
        let n = sorted.count
        guard n > 1 else { return [] }
        var assigned = [Bool](repeating: false, count: n)
        var groups: [PhotoGroup] = []

        for i in 0..<(n - 1) {
            if assigned[i] { continue }
            let rep = sorted[i]
            var members: [GroupMember] = []
            var memberItems: [GroupItem] = []
            var j = i + 1
            while j < n && sorted[j].time - rep.time <= windowSeconds {
                if !assigned[j],
                   let d = distance(rep.item.id, sorted[j].item.id),
                   d <= maxDistance {
                    members.append(GroupMember(
                        id: sorted[j].item.id,
                        hamming: PerceptualHash.hamming(rep.item.hash, sorted[j].item.hash),
                        distance: d
                    ))
                    memberItems.append(sorted[j].item)
                    assigned[j] = true
                }
                j += 1
            }
            if !members.isEmpty {
                assigned[i] = true
                var keeper = rep.item
                for m in memberItems where m.isBetterKeeper(than: keeper) { keeper = m }
                groups.append(PhotoGroup(
                    representativeId: rep.item.id,
                    keeperId: keeper.id,
                    members: members
                ))
            }
        }
        return groups
    }
}
