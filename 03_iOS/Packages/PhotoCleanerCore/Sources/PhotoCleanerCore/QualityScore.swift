import Foundation

/// Các tín hiệu chất lượng của MỘT ảnh, mỗi tín hiệu trong [0, 1]; nil = không đo được (ảnh không có mặt, máy cũ...).
/// Tín hiệu do tầng Vision/Core Image tính trên thumbnail; lõi chỉ gộp và so sánh.
public struct QualitySignals: Sendable, Equatable, Codable {
    /// Chất lượng khuôn mặt (Vision face capture quality, lấy mặt kém nhất trong ảnh có người).
    public var face: Double?
    /// Mức mở mắt, 1 = mở hết, 0 = nhắm (mặt kém nhất).
    public var eyesOpen: Double?
    /// Độ nét đã chuẩn hóa (từ điểm Laplacian).
    public var sharpness: Double?
    /// Phơi sáng: 1 = cân bằng, thấp = cháy sáng hoặc tối quá.
    public var exposure: Double?
    /// Điểm thẩm mỹ của Apple (iOS 18+), chỉ là thành phần phụ.
    public var aesthetics: Double?

    public init(face: Double? = nil, eyesOpen: Double? = nil, sharpness: Double? = nil,
                exposure: Double? = nil, aesthetics: Double? = nil) {
        self.face = face; self.eyesOpen = eyesOpen; self.sharpness = sharpness
        self.exposure = exposure; self.aesthetics = aesthetics
    }
}

/// Lý do chính khiến ảnh thắng về chất lượng (dùng cho nhãn "Giữ · ...").
public enum QualityReason: String, Sendable, Equatable {
    case eyesOpen, face, sharpness, exposure, aesthetics, overall
}

public enum QualityScore {
    /// Trọng số (đã chia lại theo các tín hiệu có mặt, nên ảnh không có mặt vẫn so được bằng nét + phơi sáng).
    /// Thẩm mỹ tối đa 20% (đã duyệt 12/12/2026). Trọng số là giả định, chưa đo trên ảnh thật có nhãn.
    static var weights: [(KeyPath<QualitySignals, Double?>, Double)] {
        [(\.eyesOpen, 0.30), (\.face, 0.20), (\.sharpness, 0.20), (\.exposure, 0.10), (\.aesthetics, 0.20)]
    }

    /// Điểm gộp trong [0, 1]; nil nếu không có tín hiệu nào.
    public static func combined(_ s: QualitySignals) -> Double? {
        var sum = 0.0, wsum = 0.0
        for (path, w) in weights {
            if let v = s[keyPath: path] { sum += w * min(1, max(0, v)); wsum += w }
        }
        return wsum > 0 ? sum / wsum : nil
    }

    /// Chênh tối thiểu để đổi ảnh giữ khỏi ảnh mà luật cơ bản (`isBetterKeeper`) đã chọn.
    /// Dưới mức này coi như ngang nhau, giữ nguyên để không đổi lung tung vì nhiễu.
    public static let switchMargin = 0.08

    /// Tín hiệu mà `a` hơn `b` rõ nhất (cho nhãn lý do).
    public static func reason(_ a: QualitySignals, over b: QualitySignals) -> QualityReason {
        var best: (QualityReason, Double) = (.overall, 0)
        let pairs: [(QualityReason, KeyPath<QualitySignals, Double?>)] = [
            (.eyesOpen, \.eyesOpen), (.face, \.face), (.sharpness, \.sharpness),
            (.exposure, \.exposure), (.aesthetics, \.aesthetics)
        ]
        for (r, p) in pairs {
            if let x = a[keyPath: p], let y = b[keyPath: p], x - y > best.1 { best = (r, x - y) }
        }
        return best.0
    }

    /// Chọn ảnh giữ của nhóm. `base` là ảnh luật cơ bản đã chọn (`PhotoGroup.keeperId`).
    /// - Ảnh yêu thích luôn thắng (base không phải yêu thích mà nhóm có ảnh yêu thích thì lấy ảnh yêu thích đầu tiên theo `ids`).
    /// - Ảnh khác chỉ thay base khi điểm cao hơn ít nhất `switchMargin`; cả hai phải có điểm.
    /// - Cùng điểm: ưu tiên thứ tự `ids` (đã sắp theo luật cơ bản).
    public static func chooseKeeper(
        base: String, ids: [String], favorites: Set<String>, edited: Set<String> = [], scores: [String: Double]
    ) -> String {
        if favorites.contains(base) { return base }
        // Ảnh yêu thích luôn được giữ: nếu base không phải yêu thích mà nhóm có ảnh yêu thích thì lấy ảnh đó (theo thứ tự ids).
        if let fav = ids.first(where: { favorites.contains($0) }) { return fav }
        // Ảnh đã chỉnh sửa (cắt, lọc, chỉnh màu) được ưu tiên giữ: người dùng đã bỏ công chỉnh. Chỉ gợi ý, không khóa cứng như yêu thích.
        if !edited.isEmpty, edited.contains(base) == false,
           let ed = ids.first(where: { edited.contains($0) }) { return ed }
        if edited.contains(base) { return base }
        guard let baseScore = scores[base] else { return base }
        var best = base
        var bestScore = baseScore
        for id in ids where id != base && !favorites.contains(id) {
            guard let s = scores[id] else { continue }
            if s > bestScore + 1e-9 && s - baseScore >= switchMargin { best = id; bestScore = s }
        }
        return best
    }
}

extension PhotoGroup {
    /// Bản sao với ảnh giữ đã chọn lại theo chất lượng. Đại diện nhóm và thành viên không đổi (nhóm vẫn đúng).
    public func rekeyed(favorites: Set<String>, edited: Set<String> = [], scores: [String: Double]) -> PhotoGroup {
        let keeper = QualityScore.chooseKeeper(base: keeperId, ids: allIds, favorites: favorites, edited: edited, scores: scores)
        guard keeper != keeperId else { return self }
        return PhotoGroup(representativeId: representativeId, keeperId: keeper, members: members)
    }
}
