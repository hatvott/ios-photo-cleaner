import Foundation

/// Ước tính dung lượng còn nằm trong "Đã xóa gần đây" từ các lần xóa của chính app (PhotoKit không cho đọc album này).
/// Số chỉ là ước tính: người dùng xóa tay trong app Ảnh thì không biết chắc; xử lý bằng 3 lớp:
/// nút "Tôi đã xóa rồi", dung lượng trống của máy tăng lại, và mỗi khoản tự hết hạn sau 30 ngày.
struct RecentlyDeletedTracker: Codable, Equatable {
    struct Entry: Codable, Equatable {
        var date: Date
        var bytes: Int64
    }

    static let retentionDays = 30
    /// Dung lượng trống tăng từ 80% số đang nhớ trở lên thì coi như đã làm trống (dung lượng trống dao động nên chỉ dùng để ẩn thẻ).
    static let releasedFraction = 0.8

    private(set) var entries: [Entry] = []
    /// Dung lượng trống của máy ngay sau lần xóa gần nhất.
    private(set) var freeAfterLastDeletion: Int64?

    mutating func record(bytes: Int64, free: Int64?, now: Date = Date()) {
        guard bytes > 0 else { return }
        entries.append(Entry(date: now, bytes: bytes))
        freeAfterLastDeletion = free
    }

    /// Bỏ khoản quá 30 ngày; nếu dung lượng trống đã tăng lại tương ứng thì bỏ hết.
    mutating func refresh(freeNow: Int64?, now: Date = Date()) {
        let limit = TimeInterval(Self.retentionDays * 86_400)
        entries.removeAll { now.timeIntervalSince($0.date) >= limit }
        if let base = freeAfterLastDeletion, let freeNow, pendingBytes > 0,
           Double(freeNow - base) >= Self.releasedFraction * Double(pendingBytes) {
            clear()
        }
        if entries.isEmpty { freeAfterLastDeletion = nil }
    }

    mutating func clear() {
        entries = []
        freeAfterLastDeletion = nil
    }

    var pendingBytes: Int64 { entries.reduce(0) { $0 + $1.bytes } }

    /// Khoản cũ nhất sẽ tự hết hạn vào ngày này.
    var earliestExpiry: Date? {
        entries.map(\.date).min().map { $0.addingTimeInterval(TimeInterval(Self.retentionDays * 86_400)) }
    }
}
