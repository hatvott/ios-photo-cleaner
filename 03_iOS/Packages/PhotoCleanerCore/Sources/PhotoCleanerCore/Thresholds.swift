import Foundation

/// Ngưỡng phát hiện, đọc từ `thresholds.json`.
/// MỌI GIÁ TRỊ LÀ GIẢ ĐỊNH KHỞI ĐẦU, CHƯA ĐO trên ảnh thật: chờ M1 (bộ 2.000 ảnh có nhãn, đường precision-recall).
/// Khoảng cách feature print là Euclid giữa vector đã chuẩn hóa độ dài 1 (thang 0–2, mọi revision Vision; xem
/// FeaturePrintService); thang điểm nét cố định ở 128x128 (xem `BlurMetric`).
public struct Thresholds: Codable, Equatable, Sendable {
    public struct AutoSelect: Codable, Equatable, Sendable {
        public var duplicate: Bool
        public var similar: Bool
        public var blurry: Bool
        /// Ảnh chụp màn hình còn mới (chưa quá `oldScreenshotDays`).
        public var screenshot: Bool
        public var oldScreenshot: Bool
        public var largeVideo: Bool

        public init(
            duplicate: Bool, similar: Bool, blurry: Bool, screenshot: Bool, oldScreenshot: Bool, largeVideo: Bool
        ) {
            self.duplicate = duplicate
            self.similar = similar
            self.blurry = blurry
            self.screenshot = screenshot
            self.oldScreenshot = oldScreenshot
            self.largeVideo = largeVideo
        }
    }

    /// Tăng khi đổi thuật toán/thang điểm: ảnh đã phân tích bản cũ sẽ được quét lại.
    public var algorithmVersion: Int
    /// Ghi chú trạng thái số, vd "TAM_CHO_DO_M1".
    public var status: String
    public var thumbnailLongSide: Int

    /// Ngưỡng Hamming lọc ứng viên trùng (hash gốc).
    public var phashCandidateMaxHamming: Int
    /// Ngưỡng Hamming cho biến thể xoay và viền cắt.
    public var phashVariantMaxHamming: Int
    /// So thêm hash xoay 90/180/270 (cặp khớp nhờ xoay cần feature print ảnh xoay, không tự chọn xóa).
    public var matchRotations: Bool
    /// So thêm hash vùng giữa để bắt ảnh bị cắt viền (không tự chọn xóa).
    public var matchCroppedBorders: Bool
    /// Khoảng cách feature print tối đa để coi là trùng.
    public var duplicateMaxDistance: Float

    public var similarWindowSeconds: Double
    public var similarMaxDistance: Float

    /// Cạnh ảnh chuẩn để đo độ nét (128 khớp Android; không phụ thuộc cỡ thumbnail).
    public var blurNormalizedSide: Int
    /// Điểm nét (ô nét nhất, ảnh chuẩn 128x128) dưới mức này là ứng viên mờ. 250 là ngưỡng Android, chưa đo lại.
    public var blurCandidateBelow: Double
    /// Ảnh có độ lệch chuẩn xám thấp hơn mức này bị bỏ qua (ảnh phẳng).
    public var minContrast: Double
    public var blurGrid: Int

    /// Vùng biên quanh mọi ngưỡng (tỷ lệ): ảnh trong vùng này không bao giờ tự chọn. Xem `SelectionPolicy`.
    public var borderlineMargin: Double

    /// Video từ mức này trở lên là "video lớn" (byte). Mặc định 50 MiB như Android, sàn 25 MiB.
    public var largeVideoMinBytes: Int64
    /// Ảnh chụp màn hình cũ hơn số ngày này vào nhóm "chụp màn hình cũ".
    public var oldScreenshotDays: Double

    public var autoSelect: AutoSelect

    public init(
        algorithmVersion: Int, status: String, thumbnailLongSide: Int,
        phashCandidateMaxHamming: Int, phashVariantMaxHamming: Int,
        matchRotations: Bool, matchCroppedBorders: Bool, duplicateMaxDistance: Float,
        similarWindowSeconds: Double, similarMaxDistance: Float,
        blurNormalizedSide: Int, blurCandidateBelow: Double, minContrast: Double, blurGrid: Int,
        borderlineMargin: Double, largeVideoMinBytes: Int64, oldScreenshotDays: Double,
        autoSelect: AutoSelect
    ) {
        self.algorithmVersion = algorithmVersion
        self.status = status
        self.thumbnailLongSide = thumbnailLongSide
        self.phashCandidateMaxHamming = phashCandidateMaxHamming
        self.phashVariantMaxHamming = phashVariantMaxHamming
        self.matchRotations = matchRotations
        self.matchCroppedBorders = matchCroppedBorders
        self.duplicateMaxDistance = duplicateMaxDistance
        self.similarWindowSeconds = similarWindowSeconds
        self.similarMaxDistance = similarMaxDistance
        self.blurNormalizedSide = blurNormalizedSide
        self.blurCandidateBelow = blurCandidateBelow
        self.minContrast = minContrast
        self.blurGrid = blurGrid
        self.borderlineMargin = borderlineMargin
        self.largeVideoMinBytes = largeVideoMinBytes
        self.oldScreenshotDays = oldScreenshotDays
        self.autoSelect = autoSelect
    }

    /// Dùng khi không đọc được thresholds.json. Phải khớp giá trị trong file JSON (có test kiểm).
    public static let fallback = Thresholds(
        algorithmVersion: 2,
        status: "TAM_CHO_DO_M1",
        thumbnailLongSide: 512,
        phashCandidateMaxHamming: 15,
        phashVariantMaxHamming: 12,
        matchRotations: true,
        matchCroppedBorders: true,
        duplicateMaxDistance: 0.4,
        similarWindowSeconds: 120,
        similarMaxDistance: 0.8,
        blurNormalizedSide: 128,
        blurCandidateBelow: 250,
        minContrast: 12,
        blurGrid: 3,
        borderlineMargin: 0.25,
        largeVideoMinBytes: 52_428_800,
        oldScreenshotDays: 30,
        autoSelect: AutoSelect(
            duplicate: true, similar: false, blurry: true,
            screenshot: false, oldScreenshot: true, largeVideo: false
        )
    )

    public static func decode(from data: Data) throws -> Thresholds {
        try JSONDecoder().decode(Thresholds.self, from: data)
    }

    /// Chính sách chọn dựng từ vùng biên.
    public var selectionPolicy: SelectionPolicy { SelectionPolicy(borderlineMargin: borderlineMargin) }

    /// Ngưỡng video đã kẹp theo sàn 25 MiB.
    public var effectiveLargeVideoMinBytes: Int64 { LargeVideoRule.clampedMinBytes(largeVideoMinBytes) }
}
