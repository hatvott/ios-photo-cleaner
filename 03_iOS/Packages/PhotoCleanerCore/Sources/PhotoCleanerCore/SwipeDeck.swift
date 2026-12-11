/// Chế độ vuốt: duyệt lần lượt một chồng ảnh, mỗi ảnh chọn "đánh dấu xóa" hoặc "giữ", hoàn tác được nhiều bước.
/// Kiểu thuần: không giữ lựa chọn của app và không xóa gì. Mỗi thao tác trả về `Change` để nơi gọi áp vào lựa chọn.
public struct SwipeDeck: Sendable, Equatable {
    public enum Choice: Sendable, Equatable {
        case delete, keep
    }

    /// Trạng thái chọn mới của một ảnh.
    public struct Change: Sendable, Equatable {
        public let id: String
        public let isSelected: Bool

        public init(id: String, isSelected: Bool) {
            self.id = id
            self.isSelected = isSelected
        }
    }

    private struct Step: Sendable, Equatable {
        let id: String
        let wasSelected: Bool
        let choice: Choice
    }

    private var ids: [String]
    /// Các ảnh đã duyệt, theo thứ tự: luôn ứng với đúng `ids[0..<history.count]`.
    private var history: [Step] = []

    /// Id lặp (một ảnh nằm ở nhiều nhóm) chỉ duyệt một lần.
    public init(ids: [String]) {
        var seen = Set<String>()
        self.ids = ids.filter { seen.insert($0).inserted }
    }

    public var count: Int { ids.count }
    public var reviewedCount: Int { history.count }
    /// Ảnh đang chờ quyết định; nil khi đã duyệt hết (hoặc chồng rỗng).
    public var current: String? { history.count < ids.count ? ids[history.count] : nil }
    public var canUndo: Bool { !history.isEmpty }
    public var lastChoice: Choice? { history.last?.choice }
    public var markedCount: Int { history.filter { $0.choice == .delete }.count }

    /// Quyết định cho ảnh hiện tại. `wasSelected` là trạng thái chọn trước đó, dùng khi hoàn tác.
    public mutating func decide(_ choice: Choice, wasSelected: Bool) -> Change? {
        guard let id = current else { return nil }
        history.append(Step(id: id, wasSelected: wasSelected, choice: choice))
        return Change(id: id, isSelected: choice == .delete)
    }

    /// Quay lại ảnh vừa duyệt và trả lại trạng thái chọn trước khi quyết định.
    public mutating func undo() -> Change? {
        guard let step = history.popLast() else { return nil }
        return Change(id: step.id, isSelected: step.wasSelected)
    }

    /// Bỏ ảnh không còn tồn tại (đã xóa sau khi xem lại): vị trí đang duyệt giữ đúng ảnh kế tiếp.
    public mutating func prune(keeping exists: (String) -> Bool) {
        history.removeAll { !exists($0.id) }
        ids.removeAll { !exists($0) }
    }
}
