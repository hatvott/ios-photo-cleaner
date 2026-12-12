import Foundation

/// Đếm số ảnh đã xóa trong ngày (theo lịch địa phương) để áp giới hạn bản miễn phí.
///
/// Đánh đổi (chấp nhận ở bản đầu):
/// - Lưu trong UserDefaults: gỡ app cài lại thì bộ đếm về 0 (xóa nhiều hơn 50 ảnh/ngày được).
///   Muốn chặt hơn thì chuyển 2 khóa sang Keychain (tồn tại qua gỡ app); chưa làm vì tăng độ phức tạp.
/// - Chỉnh giờ máy TIẾN sang ngày sau thì reset (không chống được khi offline). Chỉnh LÙI thì bộ đếm vẫn giữ tới khi
///   giờ thật qua mốc lần xóa cuối (tối đa `maxClockSkew` = 48 giờ, để lỡ chỉnh nhầm năm không bị khóa cả năm).
/// - Đổi múi giờ: đếm theo lịch địa phương hiện tại; bay về phía tây có thể được thêm một lượt 50 ảnh trong cùng khoảng
///   thời gian thật. Chấp nhận.
/// - Số liệu chỉ tính ảnh xóa qua app này, không phải ảnh xóa ở nơi khác.
/// - Quá nửa đêm: giá trị tính lại mỗi lần đọc (theo `now()`), nhưng màn hình chỉ vẽ lại khi có
///   sự kiện SwiftUI khác; không có timer ngầm.
///
/// Cách dùng: gọi `canDelete(count:)` trước khi xóa, gọi `recordDeletion(count:)` CHỈ khi PhotoKit
/// báo xóa thành công (người dùng có thể bấm Hủy ở hộp thoại hệ thống).
@MainActor
final class DeletionQuota: ObservableObject {
    private enum Key {
        static let day = "deletionQuota.day"      // Int dạng yyyyMMdd theo lịch địa phương
        static let count = "deletionQuota.count"  // số ảnh đã xóa trong ngày đó
        static let stamp = "deletionQuota.stamp"  // thời điểm (giây từ 1970) của lần ghi nhận cuối, để phát hiện chỉnh giờ lùi
    }

    /// Chỉnh giờ máy lùi tối đa bấy nhiêu giây thì vẫn coi là cùng kỳ hạn mức.
    static let maxClockSkew: TimeInterval = 48 * 3600

    let dailyLimit: Int
    /// Tắt thì `remainingToday` luôn nil (không giới hạn).
    let enforcesLimit: Bool

    /// Đồng bộ từ `StoreService.isUnlocked` (xem TICH_HOP.md). Mở khóa thì không giới hạn.
    @Published var isUnlocked: Bool

    @Published private var storedDay: Int
    @Published private var storedCount: Int
    private var storedStamp: Double

    private let defaults: UserDefaults
    private let calendar: Calendar
    private let now: () -> Date

    init(
        defaults: UserDefaults = .standard,
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping () -> Date = Date.init,
        dailyLimit: Int = StoreConfig.freeDailyDeleteLimit,
        isUnlocked: Bool = false,
        enforcesLimit: Bool = StoreConfig.enforceDailyLimit
    ) {
        self.enforcesLimit = enforcesLimit
        self.defaults = defaults
        self.calendar = calendar
        self.now = now
        self.dailyLimit = dailyLimit
        self.isUnlocked = isUnlocked
        self.storedDay = defaults.integer(forKey: Key.day)
        self.storedCount = defaults.integer(forKey: Key.count)
        self.storedStamp = defaults.double(forKey: Key.stamp)
    }

    /// Số ảnh đã xóa hôm nay (0 nếu bộ đếm là của ngày khác).
    var usedToday: Int {
        isCurrentPeriod(at: now()) ? max(storedCount, 0) : 0
    }

    /// Số ảnh còn được xóa hôm nay; `nil` nghĩa là không giới hạn (đã mở khóa).
    var remainingToday: Int? {
        (isUnlocked || !enforcesLimit) ? nil : max(dailyLimit - usedToday, 0)
    }

    /// Còn xóa được `count` ảnh nữa không. `count <= 0` luôn đúng (không có gì để xóa).
    func canDelete(count: Int) -> Bool {
        guard count > 0 else { return true }
        guard let remaining = remainingToday else { return true }
        return count <= remaining
    }

    /// Ghi nhận sau khi xóa thành công. Bỏ qua `count <= 0`.
    /// Vẫn ghi khi đã mở khóa, để số liệu đúng nếu giao dịch bị hoàn tiền sau đó.
    func recordDeletion(count: Int) {
        guard count > 0 else { return }
        let current = now()
        if !isCurrentPeriod(at: current) {
            storedDay = dayKey(for: current)
            storedCount = 0
            storedStamp = 0
        }
        storedCount = max(storedCount, 0) + count
        // max: chỉnh giờ lùi rồi xóa tiếp không được làm hẹp cửa sổ chống reset.
        storedStamp = max(storedStamp, current.timeIntervalSince1970)
        defaults.set(storedDay, forKey: Key.day)
        defaults.set(storedCount, forKey: Key.count)
        defaults.set(storedStamp, forKey: Key.stamp)
    }

    /// Bộ đếm đang lưu còn hiệu lực tại `date`: cùng ngày lịch, hoặc lần ghi nhận cuối nằm ở "tương lai" gần
    /// (giờ máy bị chỉnh lùi / đổi múi giờ).
    private func isCurrentPeriod(at date: Date) -> Bool {
        if storedDay == dayKey(for: date) { return true }
        let ahead = storedStamp - date.timeIntervalSince1970
        return ahead > 0 && ahead <= Self.maxClockSkew
    }

    private func dayKey(for date: Date) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }
}
