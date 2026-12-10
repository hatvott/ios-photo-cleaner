import Foundation

/// Dung lượng trống / tổng của máy, chỉ để hiển thị cho người dùng (PrivacyInfo: DiskSpace 85F4.1).
struct DeviceStorage: Equatable {
    var free: Int64
    var total: Int64

    var used: Int64 { max(0, total - free) }
    var usedFraction: Double { total > 0 ? min(1, Double(used) / Double(total)) : 0 }

    static func current() -> DeviceStorage? {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        let keys: Set<URLResourceKey> = [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]
        guard let values = try? url.resourceValues(forKeys: keys),
              let free = values.volumeAvailableCapacityForImportantUsage,
              let total = values.volumeTotalCapacity,
              total > 0 else { return nil }
        return DeviceStorage(free: free, total: Int64(total))
    }
}
