import Foundation

/// Đếm số ảnh đã xóa trong ngày (theo lịch địa phương) để áp giới hạn bản miễn phí.
///
/// Đánh đổi (chấp nhận ở bản đầu):
/// - Lưu trong UserDefaults: gỡ app cài lại thì bộ đếm về 0 (xóa nhiều hơn 50 ảnh/ngày được).
///   Muốn chặt hơn thì chuyển 2 khóa sang Keychain (tồn tại qua gỡ app); chưa làm vì tăng độ phức tạp.
/// - Người dùng chỉnh ngày giờ máy sang ngày khác cũng reset. Không chống, vì chi phí cao hơn lợi ích.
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
    }

    let dailyLimit: Int

    /// Đồng bộ từ `StoreService.isUnlocked` (xem TICH_HOP.md). Mở khóa thì không giới hạn.
    @Published var isUnlocked: Bool

    @Published private var storedDay: Int
    @Published private var storedCount: Int

    private let defaults: UserDefaults
    private let calendar: Calendar
    private let now: () -> Date

    init(
        defaults: UserDefaults = .standard,
        calendar: Calendar = .autoupdatingCurrent,
        now: @escaping () -> Date = Date.init,
        dailyLimit: Int = StoreConfig.freeDailyDeleteLimit,
        isUnlocked: Bool = false
    ) {
        self.defaults = defaults
        self.calendar = calendar
        self.now = now
        self.dailyLimit = dailyLimit
        self.isUnlocked = isUnlocked
        self.storedDay = defaults.integer(forKey: Key.day)
        self.storedCount = defaults.integer(forKey: Key.count)
    }

    /// Số ảnh đã xóa hôm nay (0 nếu bộ đếm là của ngày khác).
    var usedToday: Int {
        storedDay == dayKey(for: now()) ? max(storedCount, 0) : 0
    }

    /// Số ảnh còn được xóa hôm nay; `nil` nghĩa là không giới hạn (đã mở khóa).
    var remainingToday: Int? {
        isUnlocked ? nil : max(dailyLimit - usedToday, 0)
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
        let today = dayKey(for: now())
        if storedDay != today {
            storedDay = today
            storedCount = 0
        }
        storedCount += count
        defaults.set(storedDay, forKey: Key.day)
        defaults.set(storedCount, forKey: Key.count)
    }

    private func dayKey(for date: Date) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10_000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }
}
