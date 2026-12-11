import Foundation

/// Một lần xóa thành công (iOS đã xác nhận).
public struct CleanupRecord: Codable, Equatable, Sendable {
    public let date: Date
    public let itemCount: Int
    public let freedBytes: Int64
    /// Có ít nhất một mục chỉ biết dung lượng ước tính.
    public let isEstimated: Bool

    public init(date: Date, itemCount: Int, freedBytes: Int64, isEstimated: Bool) {
        self.date = date
        self.itemCount = itemCount
        self.freedBytes = freedBytes
        self.isEstimated = isEstimated
    }
}

/// Tổng của một ngày.
public struct CleanupDay: Equatable, Identifiable, Sendable {
    /// 0 giờ của ngày theo lịch truyền vào.
    public let day: Date
    public let itemCount: Int
    public let freedBytes: Int64
    public let isEstimated: Bool

    public var id: Date { day }
}

/// Lịch sử dọn dẹp, lưu thành tệp JSON riêng: không nằm trong chỉ mục nên xóa chỉ mục hay quét lại không mất.
public struct CleanupHistory: Equatable, Sendable {
    public private(set) var records: [CleanupRecord]

    public init(records: [CleanupRecord] = []) {
        self.records = records
    }

    public var totalItems: Int { records.reduce(0) { $0 + $1.itemCount } }
    public var totalBytes: Int64 { records.reduce(0) { $0 + $1.freedBytes } }
    public var isEstimated: Bool { records.contains { $0.isEstimated } }

    /// Gộp theo ngày, mới nhất trước. Chỉ có những ngày có xóa.
    public func days(calendar: Calendar) -> [CleanupDay] {
        Dictionary(grouping: records) { calendar.startOfDay(for: $0.date) }
            .map { day, items in
                let sum = CleanupHistory(records: items)
                return CleanupDay(day: day, itemCount: sum.totalItems, freedBytes: sum.totalBytes, isEstimated: sum.isEstimated)
            }
            .sorted { $0.day > $1.day }
    }

    /// Chưa có tệp: lịch sử rỗng. Tệp hỏng: đổi tên thành `.bad` (giữ lại) rồi bắt đầu rỗng.
    /// Lỗi đọc khác thì ném lên, để nơi gọi không ghi đè mất lịch sử đang có.
    public static func load(from url: URL) throws -> CleanupHistory {
        guard FileManager.default.fileExists(atPath: url.path) else { return CleanupHistory() }
        let data = try Data(contentsOf: url)
        do {
            return CleanupHistory(records: try JSONDecoder().decode([CleanupRecord].self, from: data))
        } catch {
            let bad = url.appendingPathExtension("bad")
            try? FileManager.default.removeItem(at: bad)
            try FileManager.default.moveItem(at: url, to: bad)
            return CleanupHistory()
        }
    }

    /// Thêm một lần xóa và ghi xuống đĩa; trả về lịch sử mới. Lần xóa không có mục nào thì không ghi.
    @discardableResult
    public static func append(_ record: CleanupRecord, at url: URL) throws -> CleanupHistory {
        var history = try load(from: url)
        guard record.itemCount > 0 else { return history }
        history.records.append(record)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(history.records).write(to: url, options: .atomic)
        return history
    }
}
