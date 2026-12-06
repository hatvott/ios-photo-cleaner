import Foundation

/// Hằng số tập trung cho phần mua trong app. Đổi ở đây, không rải trong mã.
enum StoreConfig {
    /// Product id của gói mở khóa (non-consumable). Phải trùng App Store Connect và Products.storekit.
    static let unlockProductId = "com.hatvott.photocleaner.unlock"

    /// Số ảnh được xóa miễn phí mỗi ngày (quyết định chủ máy 06/12/2026).
    static let freeDailyDeleteLimit = 50

    // TODO: thay bằng URL thật trước khi nộp App Store (chính sách quyền riêng tư là bắt buộc).
    static let privacyPolicyURL = URL(string: "https://example.com/TODO-privacy-policy")!
    // TODO: thay bằng URL điều khoản riêng, hoặc dùng EULA chuẩn của Apple nếu không soạn riêng.
    static let termsOfUseURL = URL(string: "https://example.com/TODO-terms-of-use")!
}
