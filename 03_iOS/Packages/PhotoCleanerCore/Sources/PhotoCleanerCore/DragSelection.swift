import Foundation
import CoreGraphics

/// Chọn bằng cách kéo ngón tay qua lưới (như app Ảnh): mọi ô mà đường kéo đi qua được đặt cùng trạng thái
/// với ô bắt đầu. Hàm thuần để kiểm bằng test; phần cử chỉ nằm ở giao diện.
public enum DragSelection {
    /// Id các ô mà đường kéo chạm tới, theo thứ tự lần đầu chạm. `path` là các điểm ngón tay đi qua (cùng hệ tọa độ
    /// với `frames`). Giữa hai điểm liên tiếp lấy mẫu thêm để kéo nhanh/đường chéo không bỏ sót ô.
    public static func touchedIds(frames: [(id: String, frame: CGRect)], path: [CGPoint]) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        func hit(_ p: CGPoint) {
            for cell in frames where cell.frame.contains(p) && seen.insert(cell.id).inserted {
                out.append(cell.id)
            }
        }
        let step: CGFloat = 8
        var previous: CGPoint?
        for point in path {
            if let a = previous {
                let dx = point.x - a.x, dy = point.y - a.y
                let n = max(1, Int((hypot(dx, dy) / step).rounded(.up)))
                for i in 1...n {
                    let t = CGFloat(i) / CGFloat(n)
                    hit(CGPoint(x: a.x + dx * t, y: a.y + dy * t))
                }
            } else {
                hit(point)
            }
            previous = point
        }
        return out
    }

    /// Ô được phép bị kéo trúng: không phải ảnh giữ, không phải ảnh yêu thích.
    public static func eligible(ids: [String], blocked: Set<String>) -> [String] {
        ids.filter { !blocked.contains($0) }
    }
}
