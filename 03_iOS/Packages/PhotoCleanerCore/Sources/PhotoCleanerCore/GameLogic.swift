import Foundation

/// Logic thuần của game chờ quét (BRD-2, ADR-002). Không phụ thuộc UI/PhotoKit để test được trên CI.

public enum GameKind: Sendable, Equatable, CaseIterable {
    case memory, swipe
}

/// Chọn ngẫu nhiên một trong hai game, không lặp một game quá 2 lần liên tiếp.
public struct GamePicker: Sendable, Equatable {
    public private(set) var history: [GameKind]

    public init(history: [GameKind] = []) { self.history = history }

    public mutating func next<G: RandomNumberGenerator>(using g: inout G) -> GameKind {
        var pick = GameKind.allCases.randomElement(using: &g) ?? .memory
        if history.count >= 2, history[history.count - 1] == pick, history[history.count - 2] == pick {
            pick = (pick == .memory) ? .swipe : .memory
        }
        history.append(pick)
        if history.count > 8 { history.removeFirst(history.count - 8) }
        return pick
    }
}

/// Ước tính thời gian quét còn lại và điều kiện hiện nút "Chơi trong lúc chờ".
public enum ScanGate {
    /// Dưới ngưỡng này (giây) thì không hiện nút (BRD-2 mục 7).
    public static let minRemainingSeconds: TimeInterval = 20

    /// nil khi chưa đủ dữ liệu (chưa quá 3 giây hoặc chưa xử lý được gì).
    public static func remainingSeconds(elapsed: TimeInterval, processedFraction: Double) -> TimeInterval? {
        guard elapsed >= 3, processedFraction > 0, processedFraction < 1 else { return nil }
        return elapsed * (1 - processedFraction) / processedFraction
    }

    public static func shouldOffer(elapsed: TimeInterval, processedFraction: Double) -> Bool {
        guard let rest = remainingSeconds(elapsed: elapsed, processedFraction: processedFraction) else { return false }
        return rest >= minRemainingSeconds
    }
}

/// Game 1: Ghép cặp. Lưới thẻ lật, mỗi cặp là một ảnh.
public struct MemoryGameEngine: Sendable, Equatable {
    public struct Card: Sendable, Equatable {
        public let pairId: Int
        public var isFaceUp = false
        public var isMatched = false
    }

    public enum FlipOutcome: Sendable, Equatable {
        case ignored, first, match, mismatch
    }

    public private(set) var cards: [Card]
    public private(set) var steps = 0
    private var firstIndex: Int?
    private var mismatch: [Int] = []

    public init<G: RandomNumberGenerator>(pairCount: Int, using g: inout G) {
        var ids: [Int] = []
        for p in 0..<max(0, pairCount) { ids.append(p); ids.append(p) }
        ids.shuffle(using: &g)
        cards = ids.map { Card(pairId: $0) }
    }

    public var isComplete: Bool { !cards.isEmpty && cards.allSatisfy(\.isMatched) }
    public var hasPendingMismatch: Bool { !mismatch.isEmpty }

    public mutating func flip(_ index: Int) -> FlipOutcome {
        guard mismatch.isEmpty, cards.indices.contains(index), !cards[index].isFaceUp, !cards[index].isMatched else { return .ignored }
        cards[index].isFaceUp = true
        guard let first = firstIndex else {
            firstIndex = index
            return .first
        }
        firstIndex = nil
        steps += 1
        if cards[first].pairId == cards[index].pairId {
            cards[first].isMatched = true
            cards[index].isMatched = true
            return .match
        }
        mismatch = [first, index]
        return .mismatch
    }

    /// Úp lại hai thẻ không khớp (gọi sau một nhịp ngắn).
    public mutating func resolveMismatch() {
        for i in mismatch { cards[i].isFaceUp = false }
        mismatch = []
    }
}

/// Game 2: Giữ hay xóa, 30 giây. Chỉ ghi nhận quyết định, không xóa gì.
public struct SwipeGameEngine: Sendable, Equatable {
    public enum Choice: Sendable, Equatable { case keep, delete }

    public static let defaultDuration: TimeInterval = 30

    private var ids: [String]
    private var position = 0
    public let duration: TimeInterval
    public private(set) var elapsed: TimeInterval = 0
    public private(set) var score = 0
    public private(set) var marked: [String] = []

    public init(ids: [String], duration: TimeInterval = SwipeGameEngine.defaultDuration) {
        var seen = Set<String>()
        self.ids = ids.filter { seen.insert($0).inserted }
        self.duration = duration
    }

    public var current: String? { isFinished ? nil : (position < ids.count ? ids[position] : nil) }
    public var remaining: TimeInterval { max(0, duration - elapsed) }
    public var isFinished: Bool { elapsed >= duration || position >= ids.count }

    public mutating func tick(_ seconds: TimeInterval) {
        guard !isFinished else { return }
        elapsed = min(duration, elapsed + max(0, seconds))
    }

    @discardableResult
    public mutating func decide(_ choice: Choice) -> String? {
        guard let id = current else { return nil }
        position += 1
        score += 1
        if choice == .delete { marked.append(id) }
        return id
    }
}

/// Điểm cao và chuỗi ngày chơi, lưu trên máy (Codable → UserDefaults).
public struct GameStats: Codable, Sendable, Equatable {
    public var bestMemorySteps: Int?
    public var bestSwipeScore = 0
    public var streakDays = 0
    public var lastPlayDay: Date?

    public init() {}

    public mutating func recordPlay(on date: Date, calendar: Calendar = .current) {
        let today = calendar.startOfDay(for: date)
        defer { lastPlayDay = today }
        guard let last = lastPlayDay else { streakDays = 1; return }
        let gap = calendar.dateComponents([.day], from: last, to: today).day ?? 0
        if gap == 0 { return }
        streakDays = (gap == 1) ? streakDays + 1 : 1
    }

    /// Trả true nếu là kỷ lục mới (ít bước hơn).
    @discardableResult
    public mutating func recordMemory(steps: Int) -> Bool {
        if let best = bestMemorySteps, best <= steps { return false }
        bestMemorySteps = steps
        return true
    }

    @discardableResult
    public mutating func recordSwipe(score: Int) -> Bool {
        guard score > bestSwipeScore else { return false }
        bestSwipeScore = score
        return true
    }
}
