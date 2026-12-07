import Foundation

/// Ảnh `id` cần feature print ở hướng xoay `quarterTurns` (90 độ thuận chiều kim đồng hồ) để xác nhận cặp khớp nhờ xoay.
public struct RotatedRef: Hashable, Sendable {
    public let id: String
    public let quarterTurns: Int
    public init(id: String, quarterTurns: Int) {
        self.id = id
        self.quarterTurns = quarterTurns
    }
}

/// Kết quả bước lọc ứng viên.
public struct DuplicateCandidates: Sendable, Equatable {
    /// Ảnh có ít nhất một ảnh khác khớp hash (cần feature print hướng gốc).
    public let ids: Set<String>
    /// Ảnh cần thêm feature print ở hướng xoay (chỉ cho cặp khớp nhờ xoay; thường rất ít).
    public let rotatedRequests: Set<RotatedRef>
}

/// Nhóm ảnh trùng: hash lọc ứng viên (ngưỡng rộng, chịu xoay 90/180/270 và viền cắt), closure khoảng cách xác nhận.
/// Nhóm theo ảnh đại diện, KHÔNG bắc cầu: mọi thành viên phải gần chính ảnh đại diện.
/// Ảnh đại diện luôn là ảnh tốt nhất theo `GroupItem.isBetterKeeper` trong số ảnh chưa vào nhóm.
///
/// Chi phí: so cặp O(n^2). Mỗi cặp tối đa 6 phép popcount (gốc, 3 xoay, 2 viền cắt) thay vì 1; thoát sớm khi khớp.
/// Tắt xoay/viền bằng cách không đưa `rotatedHashes`/`cropHash` vào GroupItem, hoặc đặt `variantMaxHamming` âm.
/// TODO(Mac): đo ở 50.000 ảnh (~1,25 tỉ cặp x 6 phép); chậm thì thêm multi-index hashing hoặc chia khối theo ngày.
public enum DuplicateGrouper {

    /// Id các ảnh có ít nhất một ảnh khác khớp hash. Dạng đơn giản, không xét xoay yêu cầu feature print.
    public static func candidateIds(
        items: [GroupItem], maxHamming: Int, variantMaxHamming: Int? = nil
    ) -> Set<String> {
        candidates(items: items, maxHamming: maxHamming, variantMaxHamming: variantMaxHamming).ids
    }

    /// Lọc ứng viên theo đúng thứ tự và chiều so của `group` (ảnh tốt hơn là A), để danh sách
    /// `rotatedRequests` đủ cho mọi cặp mà `group` sẽ xét.
    public static func candidates(
        items: [GroupItem], maxHamming: Int, variantMaxHamming: Int? = nil
    ) -> DuplicateCandidates {
        let variantMax = variantMaxHamming ?? maxHamming
        let sorted = items.sorted { $0.isBetterKeeper(than: $1) }
        let n = sorted.count
        guard n > 1 else { return DuplicateCandidates(ids: [], rotatedRequests: []) }
        let packed = PackedHashes(items: sorted)
        var flagged = [Bool](repeating: false, count: n)
        var rotated = Set<RotatedRef>()
        for i in 0..<(n - 1) {
            for j in (i + 1)..<n {
                if !packed.isCandidate(i, j, maxHamming: maxHamming, variantMaxHamming: variantMax) { continue }
                flagged[i] = true
                flagged[j] = true
                // Cặp hiếm: lấy danh sách cách khớp để biết có cần ảnh xoay không.
                for m in packed.matches(i, j, maxHamming: maxHamming, variantMaxHamming: variantMax)
                where m.kind == .rotated {
                    rotated.insert(RotatedRef(id: sorted[j].id, quarterTurns: m.quarterTurns))
                }
            }
        }
        var ids = Set<String>()
        for i in 0..<n where flagged[i] { ids.insert(sorted[i].id) }
        return DuplicateCandidates(ids: ids, rotatedRequests: rotated)
    }

    /// Dạng không xét xoay (khoảng cách chỉ theo cặp id). Giữ cho tương thích; `quarterTurns > 0` bị bỏ qua.
    public static func group(
        items: [GroupItem],
        maxHamming: Int,
        maxDistance: Float,
        distance: @escaping DistanceProvider
    ) -> [PhotoGroup] {
        group(
            items: items, maxHamming: maxHamming, variantMaxHamming: maxHamming, maxDistance: maxDistance,
            distance: { a, b, turns in turns == 0 ? distance(a, b) : nil }
        )
    }

    public static func group(
        items: [GroupItem],
        maxHamming: Int,
        variantMaxHamming: Int,
        maxDistance: Float,
        distance: RotatedDistanceProvider
    ) -> [PhotoGroup] {
        let sorted = items.sorted { $0.isBetterKeeper(than: $1) }
        let n = sorted.count
        guard n > 1 else { return [] }
        let packed = PackedHashes(items: sorted)
        var assigned = [Bool](repeating: false, count: n)
        var groups: [PhotoGroup] = []

        for i in 0..<(n - 1) {
            if assigned[i] { continue }
            var members: [GroupMember] = []
            for j in (i + 1)..<n {
                if assigned[j] { continue }
                if !packed.isCandidate(i, j, maxHamming: maxHamming, variantMaxHamming: variantMaxHamming) { continue }
                // Cùng id (dữ liệu lặp) không bao giờ là "ảnh trùng" của chính nó.
                if sorted[j].id == sorted[i].id { continue }
                // Thử từng cách khớp (gốc trước); một cách qua xác nhận là đủ.
                for m in packed.matches(i, j, maxHamming: maxHamming, variantMaxHamming: variantMaxHamming) {
                    guard let d = distance(sorted[i].id, sorted[j].id, m.quarterTurns), d <= maxDistance else {
                        continue
                    }
                    members.append(GroupMember(
                        id: sorted[j].id, hamming: m.hamming, distance: d,
                        matchKind: m.kind, quarterTurns: m.quarterTurns
                    ))
                    assigned[j] = true
                    break
                }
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
