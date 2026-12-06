import Foundation

/// Khoảng cách xác nhận giữa 2 ảnh theo id (vd feature print). Nil = không có dữ liệu, coi như không khớp.
public typealias DistanceProvider = (_ a: String, _ b: String) -> Float?

public struct GroupItem: Sendable, Equatable {
    public let id: String
    public let hash: UInt64
    public let date: Date?
    public let pixelWidth: Int
    public let pixelHeight: Int
    /// Điểm nét (cao hơn = nét hơn). 0 nếu chưa có.
    public let sharpness: Double
    /// Dung lượng byte, 0 nếu không biết.
    public let byteSize: Int64

    public init(
        id: String, hash: UInt64, date: Date?,
        pixelWidth: Int, pixelHeight: Int,
        sharpness: Double = 0, byteSize: Int64 = 0
    ) {
        self.id = id
        self.hash = hash
        self.date = date
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.sharpness = sharpness
        self.byteSize = byteSize
    }

    public var pixelCount: Int { pixelWidth * pixelHeight }

    /// Luật chọn ảnh giữ: độ phân giải cao hơn, rồi nét hơn, rồi dung lượng lớn hơn, cuối cùng id nhỏ hơn (để kết quả ổn định).
    public func isBetterKeeper(than other: GroupItem) -> Bool {
        if pixelCount != other.pixelCount { return pixelCount > other.pixelCount }
        if sharpness != other.sharpness { return sharpness > other.sharpness }
        if byteSize != other.byteSize { return byteSize > other.byteSize }
        return id < other.id
    }
}

public struct GroupMember: Sendable, Equatable {
    public let id: String
    /// Hamming giữa hash của thành viên và ảnh đại diện.
    public let hamming: Int
    /// Khoảng cách xác nhận (feature print) tới ảnh đại diện.
    public let distance: Float

    public init(id: String, hamming: Int, distance: Float) {
        self.id = id
        self.hamming = hamming
        self.distance = distance
    }
}

public struct PhotoGroup: Sendable, Equatable {
    public let representativeId: String
    /// Ảnh nên giữ theo luật `isBetterKeeper`.
    public let keeperId: String
    /// Các thành viên khác ảnh đại diện; mỗi thành viên đã được xác nhận gần ảnh đại diện.
    public let members: [GroupMember]

    public init(representativeId: String, keeperId: String, members: [GroupMember]) {
        self.representativeId = representativeId
        self.keeperId = keeperId
        self.members = members
    }

    public var allIds: [String] { [representativeId] + members.map { $0.id } }
}
