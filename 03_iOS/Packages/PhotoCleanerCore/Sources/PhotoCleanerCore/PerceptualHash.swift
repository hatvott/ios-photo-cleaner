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
        return hash(ofMatrix: small)
    }

    /// Hash từ ma trận 32x32 đã thu nhỏ.
    static func hash(ofMatrix small: [Double]) -> UInt64 {
        let coeffs = dctLowFrequency(small, side: resizeSide, keep: lowFreqSide)
        let acSorted = coeffs.dropFirst().sorted()
        let median = acSorted[acSorted.count / 2]
        var bits: UInt64 = 0
        for i in 1..<coeffs.count where coeffs[i] > median {
            bits |= UInt64(1) << UInt64(i)
        }
        return bits
    }

    // MARK: - Biến thể: xoay 90/180/270 và viền cắt

    /// Hash của ảnh gốc, của ảnh xoay thuận chiều kim đồng hồ 90/180/270 độ, và của vùng giữa ảnh (bỏ viền).
    public struct Variants: Sendable, Equatable {
        public let base: UInt64
        /// `rotated[k - 1]` là hash của ảnh xoay k lần 90 độ theo chiều kim đồng hồ (k = 1...3).
        public let rotated: [UInt64]
        /// Hash của vùng giữa ảnh sau khi bỏ `cropInsetFraction` mỗi cạnh; nil nếu ảnh quá nhỏ.
        public let crop: UInt64?
    }

    /// Phần viền bỏ ở MỖI cạnh khi tính `crop` (0,10 = giữ 80% mỗi chiều). GIẢ ĐỊNH, chưa đo trên ảnh cắt thật.
    public static let cropInsetFraction = 0.10

    /// Tính hash gốc + 3 hướng xoay + hash vùng giữa trong 1 lần.
    /// Hướng xoay tính trên ma trận 32x32 đã thu nhỏ (rẻ: 1 lần resize, 4 lần DCT 8x8 tần số thấp),
    /// nên với ảnh vuông chia hết cho 32 kết quả trùng đúng hash của ảnh xoay thật.
    public static func computeVariants(gray: [UInt8], width: Int, height: Int) -> Variants? {
        guard width > 0, height > 0, gray.count >= width * height else { return nil }
        let small = resizeBox(gray: gray, width: width, height: height, toSide: resizeSide)
        var matrix = small
        var hashes: [UInt64] = []
        for _ in 0..<4 {
            hashes.append(hash(ofMatrix: matrix))
            matrix = rotateClockwise(matrix, side: resizeSide)
        }
        return Variants(
            base: hashes[0],
            rotated: Array(hashes[1...3]),
            crop: computeCrop(gray: gray, width: width, height: height)
        )
    }

    /// Hash của vùng giữa ảnh. Vùng cắt tính bằng số nguyên: inset = Int(cạnh * cropInsetFraction).
    public static func computeCrop(gray: [UInt8], width: Int, height: Int) -> UInt64? {
        guard width > 0, height > 0, gray.count >= width * height else { return nil }
        let ix = Int(Double(width) * cropInsetFraction)
        let iy = Int(Double(height) * cropInsetFraction)
        let w = width - 2 * ix
        let h = height - 2 * iy
        // Vùng cắt nhỏ hơn lưới 32 thì hash không còn ý nghĩa.
        guard w >= resizeSide, h >= resizeSide else { return nil }
        var sub = [UInt8](repeating: 0, count: w * h)
        for y in 0..<h {
            let src = (y + iy) * width + ix
            for x in 0..<w { sub[y * w + x] = gray[src + x] }
        }
        return compute(gray: sub, width: w, height: h)
    }

    /// Xoay ma trận vuông 90 độ theo chiều kim đồng hồ: new[y][x] = old[n-1-x][y].
    static func rotateClockwise(_ m: [Double], side n: Int) -> [Double] {
        var out = [Double](repeating: 0, count: n * n)
        for y in 0..<n {
            for x in 0..<n {
                out[y * n + x] = m[(n - 1 - x) * n + y]
            }
        }
        return out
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
