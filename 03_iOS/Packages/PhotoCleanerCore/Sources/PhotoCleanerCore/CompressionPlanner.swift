import Foundation

/// Mức nén (BRD-1 mục 8: mặc định Cân bằng). Hệ số là giả định, chưa đo trên thiết bị: chỉnh sau khi đo.
public enum CompressionLevel: String, Sendable, CaseIterable {
    case balanced
    case high

    /// Tỷ lệ dung lượng còn lại so với gốc (ước tính).
    public var keepRatio: Double {
        switch self {
        case .balanced: return 0.55
        case .high: return 0.70
        }
    }
}

public struct CompressionCandidate: Sendable, Equatable {
    public enum Kind: Sendable { case video, photo }
    public let id: String
    public let kind: Kind
    public let byteSize: Int64
    /// false = chưa tải về máy (iCloud), không nén được.
    public let isLocal: Bool

    public init(id: String, kind: Kind, byteSize: Int64, isLocal: Bool) {
        self.id = id; self.kind = kind; self.byteSize = byteSize; self.isLocal = isLocal
    }
}

public struct CompressionEstimate: Sendable, Equatable {
    public let id: String
    public let originalBytes: Int64
    public let estimatedBytes: Int64
    public var savedBytes: Int64 { max(0, originalBytes - estimatedBytes) }
}

/// Logic thuần (US-1, US-4): chọn ứng viên và ước tính tiết kiệm. Không chạm Photos/AVFoundation.
public enum CompressionPlanner {
    /// Ngưỡng ảnh lớn (US-4): từ 8 MB.
    public static let minPhotoBytes: Int64 = 8 * 1_048_576
    /// Ngưỡng video: từ 20 MB (video nhỏ không đáng nén).
    public static let minVideoBytes: Int64 = 20 * 1_048_576

    public static func isEligible(_ c: CompressionCandidate) -> Bool {
        guard c.isLocal else { return false }
        switch c.kind {
        case .video: return c.byteSize >= minVideoBytes
        case .photo: return c.byteSize >= minPhotoBytes
        }
    }

    public static func estimate(_ c: CompressionCandidate, level: CompressionLevel = .balanced) -> CompressionEstimate {
        let est = Int64((Double(c.byteSize) * level.keepRatio).rounded())
        return CompressionEstimate(id: c.id, originalBytes: c.byteSize, estimatedBytes: est)
    }

    /// Danh sách ước tính của ứng viên đủ điều kiện, tiết kiệm nhiều nhất lên đầu.
    public static func plan(_ candidates: [CompressionCandidate], level: CompressionLevel = .balanced) -> [CompressionEstimate] {
        candidates.filter(isEligible).map { estimate($0, level: level) }
            .sorted { $0.savedBytes != $1.savedBytes ? $0.savedBytes > $1.savedBytes : $0.id < $1.id }
    }

    public static func totalSaved(_ plan: [CompressionEstimate]) -> Int64 { plan.reduce(0) { $0 + $1.savedBytes } }

    /// Bản nén dùng được: video thời lượng sai lệch ≤0,5 giây và nhỏ hơn gốc (US-2).
    public static func isValidOutput(originalDuration: Double, newDuration: Double, originalBytes: Int64, newBytes: Int64) -> Bool {
        newBytes > 0 && newBytes < originalBytes && abs(originalDuration - newDuration) <= 0.5
    }

    /// Bản nén ảnh dùng được: có dữ liệu và nhỏ hơn gốc (US-4).
    public static func isValidPhotoOutput(originalBytes: Int64, newBytes: Int64) -> Bool {
        newBytes > 0 && newBytes < originalBytes
    }
}
