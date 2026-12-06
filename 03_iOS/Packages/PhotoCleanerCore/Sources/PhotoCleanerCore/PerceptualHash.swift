import Foundation

/// pHash 64 bit từ buffer xám.
/// Quy trình: resize 32x32 (trung bình ô) -> DCT 2D -> lấy khối 8x8 tần số thấp
/// -> so 63 hệ số AC với median của chính 63 hệ số đó. Bit 0 (vị trí DC) luôn bằng 0.
/// Vì bỏ DC nên đổi độ sáng đồng đều gần như không đổi hash.
public enum PerceptualHash {
    public static let resizeSide = 32
    public static let lowFreqSide = 8

    /// Trả nil nếu kích thước không hợp lệ hoặc buffer thiếu.
    public static func compute(gray: [UInt8], width: Int, height: Int) -> UInt64? {
        guard width > 0, height > 0, gray.count >= width * height else { return nil }
        let small = resizeBox(gray: gray, width: width, height: height, toSide: resizeSide)
        let coeffs = dctLowFrequency(small, side: resizeSide, keep: lowFreqSide)
        let acSorted = coeffs.dropFirst().sorted()
        let median = acSorted[acSorted.count / 2]
        var hash: UInt64 = 0
        for i in 1..<coeffs.count where coeffs[i] > median {
            hash |= UInt64(1) << UInt64(i)
        }
        return hash
    }

    /// Khoảng cách Hamming giữa hai hash.
    public static func hamming(_ a: UInt64, _ b: UInt64) -> Int {
        (a ^ b).nonzeroBitCount
    }

    // MARK: - Nội bộ

    /// Thu nhỏ bằng trung bình ô (box). Ảnh nhỏ hơn `side` thì lặp pixel gần nhất.
    static func resizeBox(gray: [UInt8], width: Int, height: Int, toSide side: Int) -> [Double] {
        var out = [Double](repeating: 0, count: side * side)
        for dy in 0..<side {
            let y0 = dy * height / side
            let y1 = min(height, max(y0 + 1, ((dy + 1) * height + side - 1) / side))
            for dx in 0..<side {
                let x0 = dx * width / side
                let x1 = min(width, max(x0 + 1, ((dx + 1) * width + side - 1) / side))
                var sum = 0
                for y in y0..<y1 {
                    let row = y * width
                    for x in x0..<x1 {
                        sum += Int(gray[row + x])
                    }
                }
                out[dy * side + dx] = Double(sum) / Double((y1 - y0) * (x1 - x0))
            }
        }
        return out
    }

    /// cosTable[u * n + x] = cos(pi * (2x + 1) * u / (2n)), DCT-II không chuẩn hóa
    /// (hệ số chuẩn hóa đồng nhất với mọi u > 0 nên không đổi thứ tự so với median).
    private static let cosTable: [Double] = {
        let n = resizeSide
        var table = [Double](repeating: 0, count: n * n)
        for u in 0..<n {
            for x in 0..<n {
                table[u * n + x] = cos(Double.pi * Double(2 * x + 1) * Double(u) / Double(2 * n))
            }
        }
        return table
    }()

    /// DCT 2D tách hàng/cột, chỉ tính khối keep x keep tần số thấp. Kết quả index = v * keep + u.
    static func dctLowFrequency(_ pixels: [Double], side n: Int, keep k: Int) -> [Double] {
        let c = cosTable
        var rowPass = [Double](repeating: 0, count: n * k)
        for y in 0..<n {
            for u in 0..<k {
                var s = 0.0
                for x in 0..<n {
                    s += pixels[y * n + x] * c[u * n + x]
                }
                rowPass[y * k + u] = s
            }
        }
        var out = [Double](repeating: 0, count: k * k)
        for v in 0..<k {
            for u in 0..<k {
                var s = 0.0
                for y in 0..<n {
                    s += rowPass[y * k + u] * c[v * n + y]
                }
                out[v * k + u] = s
            }
        }
        return out
    }
}
