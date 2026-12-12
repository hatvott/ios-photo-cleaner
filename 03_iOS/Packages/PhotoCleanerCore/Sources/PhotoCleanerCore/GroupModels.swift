import Foundation

/// Khoảng cách xác nhận giữa 2 ảnh (vd feature print). `quarterTurnsOfB` là số lần xoay 90 độ theo chiều kim đồng hồ
/// cần áp lên ảnh B để khớp A (0 với ảnh không xoay). Nil = không có dữ liệu, coi như không khớp.
public typealias RotatedDistanceProvider = (_ a: String, _ b: String, _ quarterTurnsOfB: Int) -> Float?

/// Dạng cũ, không xét xoay.
public typealias DistanceProvider = (_ a: String, _ b: String) -> Float?

public struct GroupItem: Sendable, Equatable {
    public let id: String
    public let hash: UInt64
    /// Hash của ảnh xoay 90/180/270 độ theo chiều kim đồng hồ (đủ 3 phần tử, hoặc rỗng nếu không dùng xoay).
    public let rotatedHashes: [UInt64]
    /// Hash vùng giữa ảnh (bỏ viền), nil nếu không có.
    public let cropHash: UInt64?
    public let date: Date?
    public let pixelWidth: Int
    public let pixelHeight: Int
    /// Điểm nét (cao hơn = nét hơn). 0 nếu chưa có.
    public let sharpness: Double
    /// Dung lượng byte, 0 nếu không biết.
    public let byteSize: Int64
    public let isFavorite: Bool

    public init(
        id: String, hash: UInt64, date: Date?,
        pixelWidth: Int, pixelHeight: Int,
        sharpness: Double = 0, byteSize: Int64 = 0,
        isFavorite: Bool = false,
        rotatedHashes: [UInt64] = [], cropHash: UInt64? = nil
    ) {
        self.id = id
        self.hash = hash
        self.rotatedHashes = rotatedHashes.count == 3 ? rotatedHashes : []
        self.cropHash = cropHash
        self.date = date
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.sharpness = sharpness
        self.byteSize = byteSize
        self.isFavorite = isFavorite
    }

    public var pixelCount: Int { pixelWidth * pixelHeight }

    /// Bậc độ nét theo log2 của điểm nét: chênh dưới khoảng 2 lần coi như nét bằng nhau. Nén JPEG mạnh hay tăng sáng làm
    /// điểm Laplacian lệch 1–35% (đo bộ tổng hợp: jpeg50 +1%, tăng sáng 15% +34%), không được để nhiễu đó thắng ảnh gốc;
    /// chỉ ảnh mờ rõ mới thua. So theo bậc nguyên nên thứ tự vẫn bắc cầu. Chưa có điểm (0) xếp thấp nhất.
    public var sharpnessTier: Int { sharpness > 0 ? Int(log2(sharpness).rounded(.down)) : Int.min }

    /// Luật chọn ảnh GIỮ LẠI, theo thứ tự ưu tiên (so sánh chặt theo khóa, để thứ tự ổn định và bắc cầu):
    /// 1. ảnh yêu thích; 2. độ phân giải (số pixel) cao hơn; 3. bậc độ nét cao hơn (`sharpnessTier`);
    /// 4. dung lượng lớn hơn (cùng cỡ thì ít nén hơn, giữ bản gốc thay vì bản nén lại); 5. ảnh mới hơn; 6. id nhỏ hơn.
    public func isBetterKeeper(than other: GroupItem) -> Bool {
        if isFavorite != other.isFavorite { return isFavorite }
        if pixelCount != other.pixelCount { return pixelCount > other.pixelCount }
        if sharpnessTier != other.sharpnessTier { return sharpnessTier > other.sharpnessTier }
        if byteSize != other.byteSize { return byteSize > other.byteSize }
        if date != other.date {
            switch (date, other.date) {
            case let (a?, b?): return a > b
            case (.some, .none): return true
            default: return false
            }
        }
        return id < other.id
    }
}

/// Vì sao một ảnh được chọn giữ lại: tiêu chí đầu tiên (theo thứ tự của `isBetterKeeper`) mà nó hơn ảnh đứng nhì.
public enum KeeperReason: String, Sendable, Equatable {
    case favorite, resolution, sharpness, newer, fileSize, tieBreak
    /// Chọn theo chất lượng (Vision): mắt mở / ảnh đẹp hơn.
    case eyesOpen, betterShot
}

extension GroupItem {
    /// Giải thích vì sao `self` (ảnh giữ) thắng các ảnh `others`. `others` rỗng thì trả `.tieBreak`.
    public func keeperReason(against others: [GroupItem]) -> KeeperReason {
        guard let runnerUp = others.sorted(by: { $0.isBetterKeeper(than: $1) }).first else { return .tieBreak }
        if isFavorite != runnerUp.isFavorite { return .favorite }
        if pixelCount != runnerUp.pixelCount { return .resolution }
        if sharpnessTier != runnerUp.sharpnessTier { return .sharpness }
        if byteSize != runnerUp.byteSize { return .fileSize }
        if date != runnerUp.date { return .newer }
        return .tieBreak
    }
}

/// Cách hai ảnh được ghép qua hash.
public enum MatchKind: Int, Sendable, Equatable {
    /// Hash gốc gần nhau.
    case direct
    /// Ảnh B xoay mới khớp ảnh A.
    case rotated
    /// Vùng giữa ảnh này khớp ảnh kia (một ảnh bị cắt viền).
    case cropped
}

public struct HashMatch: Sendable, Equatable {
    public let kind: MatchKind
    /// Số lần xoay 90 độ thuận chiều kim đồng hồ áp lên ảnh B (0 trừ khi kind == .rotated).
    public let quarterTurns: Int
    public let hamming: Int
}

/// So hash 2 ảnh có tính xoay và viền cắt. Hash gốc dùng `maxHamming`, biến thể dùng `variantMaxHamming`
/// (có thể chặt hơn vì mỗi cặp có thêm 5 phép so, dễ sinh ứng viên sai hơn).
public enum HashMatcher {
    /// Mọi cách khớp của (a, b), cách `.direct` trước, còn lại theo Hamming tăng dần.
    public static func matches(
        _ a: GroupItem, _ b: GroupItem, maxHamming: Int, variantMaxHamming: Int
    ) -> [HashMatch] {
        let packed = PackedHashes(items: [a, b])
        return packed.matches(0, 1, maxHamming: maxHamming, variantMaxHamming: variantMaxHamming)
    }
}

/// Mảng hash liền khối cho vòng O(n^2): tránh truy cập thuộc tính mảng lồng trong vòng lặp nóng.
struct PackedHashes {
    let base: [UInt64]
    let r1: [UInt64]
    let r2: [UInt64]
    let r3: [UInt64]
    let hasRot: [Bool]
    let crop: [UInt64]
    let hasCrop: [Bool]

    init(items: [GroupItem]) {
        base = items.map { $0.hash }
        hasRot = items.map { $0.rotatedHashes.count == 3 }
        r1 = items.map { $0.rotatedHashes.count == 3 ? $0.rotatedHashes[0] : 0 }
        r2 = items.map { $0.rotatedHashes.count == 3 ? $0.rotatedHashes[1] : 0 }
        r3 = items.map { $0.rotatedHashes.count == 3 ? $0.rotatedHashes[2] : 0 }
        crop = items.map { $0.cropHash ?? 0 }
        hasCrop = items.map { $0.cropHash != nil }
    }

    @inline(__always)
    private func ham(_ x: UInt64, _ y: UInt64) -> Int { (x ^ y).nonzeroBitCount }

    /// Kiểm nhanh có ít nhất một cách khớp không (thoát sớm, không cấp phát).
    func isCandidate(_ i: Int, _ j: Int, maxHamming: Int, variantMaxHamming: Int) -> Bool {
        if ham(base[i], base[j]) <= maxHamming { return true }
        if hasRot[j] {
            if ham(base[i], r1[j]) <= variantMaxHamming { return true }
            if ham(base[i], r2[j]) <= variantMaxHamming { return true }
            if ham(base[i], r3[j]) <= variantMaxHamming { return true }
        }
        if hasCrop[i], ham(crop[i], base[j]) <= variantMaxHamming { return true }
        if hasCrop[j], ham(base[i], crop[j]) <= variantMaxHamming { return true }
        return false
    }

    func matches(_ i: Int, _ j: Int, maxHamming: Int, variantMaxHamming: Int) -> [HashMatch] {
        var out: [HashMatch] = []
        let direct = ham(base[i], base[j])
        if direct <= maxHamming { out.append(HashMatch(kind: .direct, quarterTurns: 0, hamming: direct)) }
        var extra: [HashMatch] = []
        if hasRot[j] {
            let hs = [r1[j], r2[j], r3[j]]
            for k in 0..<3 {
                let d = ham(base[i], hs[k])
                if d <= variantMaxHamming { extra.append(HashMatch(kind: .rotated, quarterTurns: k + 1, hamming: d)) }
            }
        }
        var cropBest: Int?
        if hasCrop[i] { cropBest = ham(crop[i], base[j]) }
        if hasCrop[j] {
            let d = ham(base[i], crop[j])
            cropBest = min(cropBest ?? d, d)
        }
        if let d = cropBest, d <= variantMaxHamming {
            extra.append(HashMatch(kind: .cropped, quarterTurns: 0, hamming: d))
        }
        extra.sort { $0.hamming < $1.hamming }
        return out + extra
    }
}

public struct GroupMember: Sendable, Equatable {
    public let id: String
    /// Hamming giữa hash của thành viên và ảnh đại diện (theo cách khớp đã xác nhận).
    public let hamming: Int
    /// Khoảng cách xác nhận (feature print) tới ảnh đại diện.
    public let distance: Float
    /// Cách khớp hash đã được xác nhận bằng khoảng cách.
    public let matchKind: MatchKind
    public let quarterTurns: Int

    public init(id: String, hamming: Int, distance: Float, matchKind: MatchKind = .direct, quarterTurns: Int = 0) {
        self.id = id
        self.hamming = hamming
        self.distance = distance
        self.matchKind = matchKind
        self.quarterTurns = quarterTurns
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
