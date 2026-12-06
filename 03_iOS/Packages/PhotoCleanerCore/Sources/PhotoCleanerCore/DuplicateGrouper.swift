import Foundation

/// Nhóm ảnh trùng: hash lọc ứng viên (ngưỡng rộng), closure khoảng cách xác nhận.
/// Nhóm theo ảnh đại diện, KHÔNG bắc cầu: mọi thành viên phải gần chính ảnh đại diện,
/// nên chuỗi A~B, B~C mà A≁C không kéo cả ba vào một nhóm (trừ khi B là đại diện và cả A, C đều gần B).
/// Ảnh đại diện luôn là ảnh tốt nhất theo `GroupItem.isBetterKeeper` trong số ảnh chưa vào nhóm.
/// So cặp O(n^2) trên mảng UInt64 liền khối. TODO(Mac): đo ở 50.000 ảnh; chậm thì thêm multi-index hashing.
public enum DuplicateGrouper {

    /// Id các ảnh có ít nhất một ảnh khác trong ngưỡng Hamming `maxHamming`.
    /// Dùng để chỉ tính feature print cho ảnh nằm trong cặp ứng viên.
    public static func candidateIds(items: [GroupItem], maxHamming: Int) -> Set<String> {
        let n = items.count
        guard n > 1 else { return [] }
        let hashes = items.map { $0.hash }
        var flagged = [Bool](repeating: false, count: n)
        for i in 0..<(n - 1) {
            for j in (i + 1)..<n {
                if flagged[i] && flagged[j] { continue }
                if PerceptualHash.hamming(hashes[i], hashes[j]) <= maxHamming {
                    flagged[i] = true
                    flagged[j] = true
                }
            }
        }
        var ids = Set<String>()
        for i in 0..<n where flagged[i] { ids.insert(items[i].id) }
        return ids
    }

    public static func group(
        items: [GroupItem],
        maxHamming: Int,
        maxDistance: Float,
        distance: DistanceProvider
    ) -> [PhotoGroup] {
        let sorted = items.sorted { $0.isBetterKeeper(than: $1) }
        let n = sorted.count
        guard n > 1 else { return [] }
        let hashes = sorted.map { $0.hash }
        var assigned = [Bool](repeating: false, count: n)
        var groups: [PhotoGroup] = []

        for i in 0..<(n - 1) {
            if assigned[i] { continue }
            var members: [GroupMember] = []
            for j in (i + 1)..<n {
                if assigned[j] { continue }
                let h = PerceptualHash.hamming(hashes[i], hashes[j])
                if h > maxHamming { continue }
                guard let d = distance(sorted[i].id, sorted[j].id), d <= maxDistance else { continue }
                members.append(GroupMember(id: sorted[j].id, hamming: h, distance: d))
                assigned[j] = true
            }
            if !members.isEmpty {
                assigned[i] = true
                groups.append(PhotoGroup(
                    representativeId: sorted[i].id,
                    keeperId: sorted[i].id,
                    members: members
                ))
            }
        }
        return groups
    }
}
