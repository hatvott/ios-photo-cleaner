import Foundation

/// Đếm số lần xóa thành công và nhớ đã hỏi đánh giá / ủng hộ chưa (UserDefaults).
/// Quy tắc (quyết định 12/12/2026): lần xóa thứ 1 xin đánh giá; lần xóa thứ 2 mời ủng hộ, CHỈ MỘT LẦN.
@MainActor
final class PromptState: ObservableObject {
    private enum Key {
        static let deletions = "prompt.successfulDeletions"
        static let askedReview = "prompt.askedReview"
        static let askedSupport = "prompt.askedSupport"
    }

    enum Prompt: Equatable { case review, support }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    var deletionRuns: Int { defaults.integer(forKey: Key.deletions) }

    /// Ghi nhận một lần xóa thành công và trả về lời nhắc cần hiện (nil = không). Mỗi lời nhắc chỉ trả đúng một lần.
    func recordSuccessfulDeletion() -> Prompt? {
        let n = deletionRuns + 1
        defaults.set(n, forKey: Key.deletions)
        if n >= 1, !defaults.bool(forKey: Key.askedReview), n == 1 {
            defaults.set(true, forKey: Key.askedReview)
            return .review
        }
        if n >= 2, !defaults.bool(forKey: Key.askedSupport), defaults.bool(forKey: Key.askedReview) {
            defaults.set(true, forKey: Key.askedSupport)
            return .support
        }
        return nil
    }
}
