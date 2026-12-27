import Foundation

public enum DocumentCategory: String, Sendable, CaseIterable {
    case document, receipt, chat
}

/// Tín hiệu một ảnh để phân nhóm tài liệu/hóa đơn/ảnh chat (US-5). Logic thuần, không chạm Vision/Photos.
public struct DocumentSignals: Sendable, Equatable {
    /// Nhãn Vision (VNClassifyImageRequest) kèm độ tin cậy 0...1.
    public let labels: [(name: String, confidence: Float)]
    /// Số ký tự đọc được (VNRecognizeTextRequest).
    public let textCharCount: Int
    public let pixelWidth: Int
    public let pixelHeight: Int
    public let isScreenshot: Bool

    public init(labels: [(name: String, confidence: Float)], textCharCount: Int,
                pixelWidth: Int, pixelHeight: Int, isScreenshot: Bool) {
        self.labels = labels; self.textCharCount = textCharCount
        self.pixelWidth = pixelWidth; self.pixelHeight = pixelHeight; self.isScreenshot = isScreenshot
    }

    public static func == (a: DocumentSignals, b: DocumentSignals) -> Bool {
        a.textCharCount == b.textCharCount && a.pixelWidth == b.pixelWidth && a.pixelHeight == b.pixelHeight
            && a.isScreenshot == b.isScreenshot && a.labels.count == b.labels.count
            && zip(a.labels, b.labels).allSatisfy { $0.name == $1.name && $0.confidence == $1.confidence }
    }
}

/// Quy tắc đơn giản, chưa đo độ đúng (mục tiêu ≥85% trên 200 ảnh mẫu): chỉ GỢI Ý nhóm, không bao giờ tự xóa.
public enum DocumentClassifier {
    public static let minConfidence: Float = 0.6
    /// Ảnh gửi qua ứng dụng chat thường bị nén xuống cạnh dài ≤ 1600 px; ảnh máy ảnh lớn hơn nhiều.
    public static let chatMaxSide = 1600
    public static let minDocumentChars = 80

    public static func classify(_ s: DocumentSignals) -> DocumentCategory? {
        // Chụp màn hình đã có nhóm riêng.
        if s.isScreenshot { return nil }
        func conf(_ keys: [String]) -> Float {
            s.labels.filter { l in keys.contains { l.name.lowercased().contains($0) } }.map(\.confidence).max() ?? 0
        }
        if conf(["receipt", "invoice", "bill"]) >= minConfidence { return .receipt }
        if conf(["document", "paper", "text", "handwriting", "menu", "poster"]) >= minConfidence
            && s.textCharCount >= minDocumentChars { return .document }
        if max(s.pixelWidth, s.pixelHeight) <= chatMaxSide && s.pixelWidth > 0 && s.textCharCount < minDocumentChars
            && conf(["screen", "document"]) < minConfidence && isChatLike(s) { return .chat }
        return nil
    }

    /// Cạnh dài đúng các cỡ ứng dụng chat hay dùng (1280, 1600, 1024, 960, 800).
    static func isChatLike(_ s: DocumentSignals) -> Bool {
        [1600, 1280, 1024, 960, 800].contains(max(s.pixelWidth, s.pixelHeight))
    }
}
