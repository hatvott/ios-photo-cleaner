import Foundation

/// Ngưỡng phát hiện, đọc từ `thresholds.json`.
/// GIÁ TRỊ KHỞI ĐẦU LÀ TẠM, CHƯA ĐO: chờ M1 (bộ 2.000 ảnh có nhãn, đường precision-recall) mới chốt.
/// Thang khoảng cách feature print và điểm Laplacian phụ thuộc revision Vision và cỡ thumbnail.
public struct Thresholds: Codable, Equatable, Sendable {
    public struct AutoSelect: Codable, Equatable, Sendable {
        public var duplicate: Bool
        public var similar: Bool
        public var blurry: Bool
        public var screenshot: Bool

        public init(duplicate: Bool, similar: Bool, blurry: Bool, screenshot: Bool) {
            self.duplicate = duplicate
            self.similar = similar
            self.blurry = blurry
            self.screenshot = screenshot
        }
    }

    /// Tăng khi đổi thuật toán/thang điểm: ảnh đã phân tích bản cũ sẽ được quét lại.
    public var algorithmVersion: Int
    /// Ghi chú trạng thái số, vd "TAM_CHO_DO_M1".
    public var status: String
    public var thumbnailLongSide: Int
    /// Ngưỡng Hamming rộng để lọc ứng viên trùng.
    public var phashCandidateMaxHamming: Int
    /// Khoảng cách feature print tối đa để coi là trùng.
    public var duplicateMaxDistance: Float
    /// Trên mức này (tới duplicateMaxDistance) là vùng biên: không tự tick.
    public var duplicateAutoSelectMaxDistance: Float
    public var similarWindowSeconds: Double
    public var similarMaxDistance: Float
    /// Điểm nét ô nét nhất dưới mức này là ứng viên mờ.
    public var blurCandidateBelow: Double
    /// Dưới mức này mới là mờ rõ (được tự tick); giữa hai mức là vùng biên.
    public var blurAutoSelectBelow: Double
    /// Ảnh có độ lệch chuẩn xám thấp hơn mức này bị bỏ qua (ảnh phẳng).
    public var minContrast: Double
    public var blurGrid: Int
    public var autoSelect: AutoSelect

    public init(
        algorithmVersion: Int, status: String, thumbnailLongSide: Int,
        phashCandidateMaxHamming: Int, duplicateMaxDistance: Float, duplicateAutoSelectMaxDistance: Float,
        similarWindowSeconds: Double, similarMaxDistance: Float,
        blurCandidateBelow: Double, blurAutoSelectBelow: Double, minContrast: Double, blurGrid: Int,
        autoSelect: AutoSelect
    ) {
        self.algorithmVersion = algorithmVersion
        self.status = status
        self.thumbnailLongSide = thumbnailLongSide
        self.phashCandidateMaxHamming = phashCandidateMaxHamming
        self.duplicateMaxDistance = duplicateMaxDistance
        self.duplicateAutoSelectMaxDistance = duplicateAutoSelectMaxDistance
        self.similarWindowSeconds = similarWindowSeconds
        self.similarMaxDistance = similarMaxDistance
        self.blurCandidateBelow = blurCandidateBelow
        self.blurAutoSelectBelow = blurAutoSelectBelow
        self.minContrast = minContrast
        self.blurGrid = blurGrid
        self.autoSelect = autoSelect
    }

    /// Dùng khi không đọc được thresholds.json. Phải khớp giá trị khởi đầu trong file JSON.
    public static let fallback = Thresholds(
        algorithmVersion: 1,
        status: "TAM_CHO_DO_M1",
        thumbnailLongSide: 512,
        phashCandidateMaxHamming: 15,
        duplicateMaxDistance: 0.4,
        duplicateAutoSelectMaxDistance: 0.25,
        similarWindowSeconds: 120,
        similarMaxDistance: 0.8,
        blurCandidateBelow: 150,
        blurAutoSelectBelow: 60,
        minContrast: 12,
        blurGrid: 3,
        autoSelect: AutoSelect(duplicate: true, similar: false, blurry: true, screenshot: true)
    )

    public static func decode(from data: Data) throws -> Thresholds {
        try JSONDecoder().decode(Thresholds.self, from: data)
    }
}
