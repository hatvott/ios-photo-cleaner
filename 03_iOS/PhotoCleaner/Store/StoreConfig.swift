import Foundation

/// Hằng số tập trung cho phần mua trong app. Đổi ở đây, không rải trong mã.
enum StoreConfig {
    /// Product id của gói mở khóa (non-consumable). Phải trùng App Store Connect và Products.storekit.
    static let unlockProductId = "com.vhs.picgon.unlock"

    /// Gói ủng hộ (tiêu thụ được, mua nhiều lần, không mở khóa gì). Thứ tự = thứ tự hiện trên màn Ủng hộ.
    static let supportProductIds = [
        "com.vhs.picgon.support2",
        "com.vhs.picgon.support3",
        "com.vhs.picgon.support5",
        "com.vhs.picgon.support10",
        "com.vhs.picgon.support20",
    ]

    /// Bật thu tiền (Premium, ủng hộ). TẮT ở bản 1.0 (quyết định 27/12/2026: bản đầu miễn phí hoàn toàn, chưa cần Paid Apps
    /// Agreement). Tắt: mọi tính năng mở sẵn, ẩn mua/ủng hộ. Bật lại khi gắn IAP vào bản nộp.
    static let paymentsEnabled = false

    /// Có áp hạn mức xóa theo ngày không. TẮT từ 12/12/2026: xóa cơ bản miễn phí không giới hạn (mô hình mới: ủng hộ + Premium
    /// 20$ cho tính năng nâng cao). Mã hạn mức giữ lại để bật lại nếu cần.
    static let enforceDailyLimit = false

    /// Số ảnh được xóa miễn phí mỗi ngày khi bật hạn mức (quyết định cũ 06/12/2026, đang tắt).
    static let freeDailyDeleteLimit = 50

    // Chính sách đăng tại repo hatvott/picgon-site (GitHub Pages); bản tiếng Anh: .../privacy-en.
    static let privacyPolicyURL = URL(string: "https://hatvott.github.io/picgon-site/privacy-vi")!
    // Điều khoản: dùng EULA chuẩn của Apple.
    static let termsOfUseURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    /// Chỉ hiện liên kết pháp lý khi đã thay URL thật. Link tới example.com là liên kết chết (App Review từ chối).
    /// Khi thay URL, Paywall và Cài đặt tự hiện lại liên kết, không cần sửa thêm.
    static func isPlaceholder(_ url: URL) -> Bool {
        url.host?.lowercased().hasSuffix("example.com") ?? true
    }

    static var showPrivacyPolicyLink: Bool { !isPlaceholder(privacyPolicyURL) }
    static var showTermsOfUseLink: Bool { !isPlaceholder(termsOfUseURL) }
}

/// Thông tin cho mục Giới thiệu. Để rỗng thì nút tương ứng bị ẩn.
enum AboutConfig {
    // TODO: điền Apple ID của app (chuỗi số trong App Store Connect) và email hỗ trợ.
    static let appStoreID = ""
    static let supportEmail = "hatvott@gmail.com"

    static var appStoreURL: URL? {
        appStoreID.isEmpty ? nil : URL(string: "https://apps.apple.com/app/id\(appStoreID)")
    }

    static var reviewURL: URL? {
        appStoreID.isEmpty ? nil : URL(string: "https://apps.apple.com/app/id\(appStoreID)?action=write-review")
    }

    static var feedbackURL: URL? {
        supportEmail.isEmpty ? nil : URL(string: "mailto:\(supportEmail)?subject=Picgon")
    }
}
