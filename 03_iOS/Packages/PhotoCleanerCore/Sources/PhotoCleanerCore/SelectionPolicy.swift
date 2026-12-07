import Foundation

/// Lý do của quyết định chọn/giữ một ảnh. UI ánh xạ sang chữ hiển thị.
public enum DecisionReason: String, Sendable, Equatable {
    /// Ảnh nên giữ trong nhóm.
    case keeper
    /// Ảnh đã là ảnh giữ ở nhóm khác nên không tự chọn xóa (vd ảnh mờ nhưng là ảnh giữ của nhóm trùng).
    case keeperElsewhere
    /// Ảnh yêu thích: không bao giờ tự chọn.
    case favorite
    /// Khớp nhờ xoay: nội dung giống nhưng khác hướng, cần người xem.
    case rotatedMatch
    /// Khớp nhờ viền cắt: bản cắt có thể là ảnh người dùng chủ ý chỉnh, cần người xem.
    case croppedMatch
    /// Sát ngưỡng (trong `borderlineMargin`): không tự chọn.
    case nearThreshold
    /// Dung lượng chỉ là ước tính: không tự chọn.
    case estimatedSize
    /// Chắc chắn qua ngưỡng nhưng loại này cấu hình không tự chọn.
    case autoSelectOff
    /// Chắc chắn qua ngưỡng và được tự chọn.
    case confident
}

/// Quyết định cho một ảnh trong kết quả. `score` là khoảng cách (nhóm), điểm nét, số ngày tuổi hoặc byte tùy loại.
public struct MemberDecision: Sendable, Equatable {
    public let id: String
    public let isKeeper: Bool
    /// Cần người dùng xem kỹ (sát ngưỡng, xoay, viền cắt, ước tính). Ảnh vùng biên KHÔNG BAO GIỜ được tự chọn.
    public let isBorderline: Bool
    public let preselected: Bool
    public let score: Double?
    public let reason: DecisionReason
}

public enum ScalarDirection: Sendable {
    /// Đạt khi giá trị nhỏ hơn hoặc bằng ngưỡng (vd điểm nét thấp, khoảng cách nhỏ).
    case atMost
    /// Đạt khi giá trị lớn hơn hoặc bằng ngưỡng (vd dung lượng video, tuổi ảnh chụp màn hình).
    case atLeast
}

/// Luật quyết định tự chọn. Mọi quyết định đều qua đây để test được ngoài iOS.
public struct SelectionPolicy: Sendable, Equatable {
    /// Tỷ lệ vùng biên quanh ngưỡng, kẹp trong [0, 0,9]. 0,25 nghĩa là trong 25% sát ngưỡng thì không tự chọn.
    public let borderlineMargin: Double

    public init(borderlineMargin: Double) {
        self.borderlineMargin = min(0.9, max(0, borderlineMargin))
    }

    /// Giá trị đạt (<= limit) nhưng nằm trong vùng biên (> limit * (1 - margin)).
    public func isBorderlineAtMost(_ value: Double, limit: Double) -> Bool {
        value > limit * (1 - borderlineMargin)
    }

    /// Giá trị đạt (>= limit) nhưng nằm trong vùng biên (< limit * (1 + margin)).
    public func isBorderlineAtLeast(_ value: Double, limit: Double) -> Bool {
        value < limit * (1 + borderlineMargin)
    }

    // MARK: - Nhóm trùng / giống

    /// Quyết định cho mọi ảnh của nhóm; ảnh giữ đứng đầu. Ảnh yêu thích, khớp xoay/viền cắt, sát ngưỡng
    /// khoảng cách và ảnh không đủ điều kiện đều không được tự chọn.
    public func decideGroup(
        _ group: PhotoGroup, maxDistance: Float, favorites: Set<String>, autoSelect: Bool
    ) -> [MemberDecision] {
        // uniquingKeysWith: id trùng không được làm app crash (uniqueKeysWithValues trap khi trùng khóa).
        let byId = Dictionary(group.members.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        var seen = Set<String>()
        var out: [MemberDecision] = []
        for id in group.allIds {
            // Mỗi ảnh chỉ có đúng 1 quyết định; id lặp (dữ liệu lỗi) bị bỏ qua.
            if !seen.insert(id).inserted { continue }
            if id == group.keeperId {
                out.append(MemberDecision(
                    id: id, isKeeper: true, isBorderline: false, preselected: false, score: nil, reason: .keeper
                ))
                continue
            }
            // Ảnh đại diện không phải ảnh giữ (nhóm giống): bằng chứng là khoảng cách tới ảnh giữ.
            let member = byId[id] ?? byId[group.keeperId]
            let distance = member.map { Double($0.distance) }
            let kind = member?.matchKind ?? .direct
            let near = distance.map { isBorderlineAtMost($0, limit: Double(maxDistance)) } ?? false

            let reason: DecisionReason
            let borderline: Bool
            if favorites.contains(id) {
                reason = .favorite; borderline = false
            } else if kind == .rotated {
                reason = .rotatedMatch; borderline = true
            } else if kind == .cropped {
                reason = .croppedMatch; borderline = true
            } else if near {
                reason = .nearThreshold; borderline = true
            } else if !autoSelect {
                reason = .autoSelectOff; borderline = false
            } else {
                reason = .confident; borderline = false
            }
            out.append(MemberDecision(
                id: id, isKeeper: false, isBorderline: borderline,
                preselected: reason == .confident, score: distance, reason: reason
            ))
        }
        out.sort { $0.isKeeper && !$1.isKeeper }
        return out
    }

    // MARK: - Mờ, chụp màn hình cũ, video lớn

    /// Quyết định cho ảnh/video đứng riêng theo một giá trị so ngưỡng. Gọi khi giá trị ĐÃ qua ngưỡng.
    public func decideScalar(
        id: String, value: Double, limit: Double, direction: ScalarDirection,
        isFavorite: Bool = false, protectedAsKeeper: Bool = false,
        valueIsEstimate: Bool = false, autoSelect: Bool
    ) -> MemberDecision {
        let near = direction == .atMost
            ? isBorderlineAtMost(value, limit: limit)
            : isBorderlineAtLeast(value, limit: limit)
        let reason: DecisionReason
        let borderline: Bool
        if protectedAsKeeper {
            reason = .keeperElsewhere; borderline = false
        } else if isFavorite {
            reason = .favorite; borderline = false
        } else if valueIsEstimate {
            reason = .estimatedSize; borderline = true
        } else if near {
            reason = .nearThreshold; borderline = true
        } else if !autoSelect {
            reason = .autoSelectOff; borderline = false
        } else {
            reason = .confident; borderline = false
        }
        return MemberDecision(
            id: id, isKeeper: false, isBorderline: borderline,
            preselected: reason == .confident, score: value, reason: reason
        )
    }
}

// MARK: - Luật phát hiện đơn giản

public enum BlurRule {
    /// Ứng viên mờ: điểm dưới ngưỡng và ảnh không phẳng (tường, trời, ảnh tối).
    public static func isBlurryCandidate(score: Double, contrast: Double, limit: Double, minContrast: Double) -> Bool {
        score < limit && contrast >= minContrast
    }
}

public enum ScreenshotRule {
    /// Số ngày từ `date` tới `now`. Nil nếu không có ngày. Ngày trong tương lai tính 0.
    public static func ageDays(of date: Date?, now: Date) -> Double? {
        guard let date else { return nil }
        return max(0, now.timeIntervalSince(date) / 86_400)
    }

    /// Cũ khi tuổi >= `olderThanDays`. Ảnh không có ngày không bao giờ coi là cũ (không đoán).
    public static func isOld(date: Date?, now: Date, olderThanDays: Double) -> Bool {
        guard let age = ageDays(of: date, now: now) else { return false }
        return age >= olderThanDays
    }
}

public enum LargeVideoRule {
    /// Android: 50 MB mặc định (50 * 1024 * 1024), sàn 25 MB, người dùng chỉnh được.
    public static let defaultMinBytes: Int64 = 50 * 1024 * 1024
    public static let floorMinBytes: Int64 = 25 * 1024 * 1024

    public static func clampedMinBytes(_ value: Int64) -> Int64 { max(floorMinBytes, value) }

    public static func isLarge(bytes: Int64, minBytes: Int64) -> Bool { bytes >= minBytes }
}

/// Ước tính dung lượng khi không có số đúng. Các hệ số là GIẢ ĐỊNH, chưa đo trên thư viện thật.
public enum SizeEstimator {
    /// Byte mỗi pixel của ảnh HEIC/JPEG iPhone (12 MP ~ 3 MB).
    public static let imageBytesPerPixel = 0.25
    /// Byte mỗi pixel mỗi giây của video iPhone HEVC (1080p30 ~ 0,8 MB/s, 4K30 ~ 3 MB/s).
    public static let videoBytesPerPixelSecond = 0.4

    public static func imageBytes(pixelWidth: Int, pixelHeight: Int) -> Int64 {
        Int64(Double(max(0, pixelWidth) * max(0, pixelHeight)) * imageBytesPerPixel)
    }

    public static func videoBytes(duration: Double, pixelWidth: Int, pixelHeight: Int) -> Int64 {
        let pixels = Double(max(0, pixelWidth) * max(0, pixelHeight))
        return Int64(max(0, duration) * pixels * videoBytesPerPixelSecond)
    }
}
