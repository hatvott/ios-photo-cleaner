import Foundation

public struct BlurAnalysis: Equatable, Sendable {
    /// Phương sai Laplacian của ô nét nhất (lưới grid x grid).
    public let sharpestCellScore: Double
    /// Phương sai Laplacian toàn ảnh.
    public let wholeImageScore: Double
    /// Độ lệch chuẩn mức xám toàn ảnh, dùng bỏ ảnh phẳng (tường, trời, tối).
    public let contrast: Double
}

/// Đo độ nét bằng phương sai Laplacian 3x3 [0 1 0; 1 -4 1; 0 1 0].
/// `analyze` phụ thuộc kích thước ảnh đầu vào; dùng `analyzeNormalized` để có thang cố định 128x128.
public enum BlurMetric {
    public static func analyze(gray: [UInt8], width: Int, height: Int, grid: Int = 3) -> BlurAnalysis? {
        guard width >= 3, height >= 3, grid >= 1, gray.count >= width * height else { return nil }
        let whole = laplacianVariance(gray: gray, stride: width, x0: 0, y0: 0, x1: width, y1: height) ?? 0
        var best = 0.0
        var found = false
        for gy in 0..<grid {
            let y0 = gy * height / grid
            let y1 = (gy + 1) * height / grid
            for gx in 0..<grid {
                let x0 = gx * width / grid
                let x1 = (gx + 1) * width / grid
                if let v = laplacianVariance(gray: gray, stride: width, x0: x0, y0: y0, x1: x1, y1: y1) {
                    best = found ? max(best, v) : v
                    found = true
                }
            }
        }
        if !found { best = whole }
        return BlurAnalysis(
            sharpestCellScore: best,
            wholeImageScore: whole,
            contrast: contrast(gray: gray, count: width * height)
        )
    }

    /// Cỡ chuẩn của thang điểm nét (khớp bản Android: ảnh xám 128x128, ngưỡng lịch sử 250).
    public static let standardSide = 128

    /// Đo độ nét trên ảnh luôn được thu về `side` x `side` (trung bình ô) trước khi tính,
    /// nên điểm không phụ thuộc cỡ thumbnail (512, 1024...). Android bóp vuông 128x128 bằng bilinear,
    /// còn đây dùng trung bình ô (ít răng cưa hơn, điểm thường thấp hơn một chút): GIẢ ĐỊNH, chưa đo, cần hiệu chuẩn lại ở M1.
    /// Ảnh nhỏ hơn `side` được phóng bằng lặp pixel (điểm thấp hơn thực tế; thumbnail 512 thì không gặp).
    public static func analyzeNormalized(
        gray: [UInt8], width: Int, height: Int, side: Int = standardSide, grid: Int = 3
    ) -> BlurAnalysis? {
        guard width >= 3, height >= 3, side >= 3, gray.count >= width * height else { return nil }
        let small = PerceptualHash.resizeBox(gray: gray, width: width, height: height, toSide: side)
        let bytes = small.map { UInt8(min(255.0, max(0.0, $0.rounded()))) }
        return analyze(gray: bytes, width: side, height: side, grid: grid)
    }

    /// Phương sai Laplacian toàn ảnh. Nil nếu ảnh nhỏ hơn 3x3.
    public static func laplacianVariance(gray: [UInt8], width: Int, height: Int) -> Double? {
        guard width >= 3, height >= 3, gray.count >= width * height else { return nil }
        return laplacianVariance(gray: gray, stride: width, x0: 0, y0: 0, x1: width, y1: height)
    }

    /// Độ lệch chuẩn mức xám của `count` pixel đầu.
    public static func contrast(gray: [UInt8], count: Int) -> Double {
        let n = min(count, gray.count)
        guard n > 0 else { return 0 }
        var sum = 0.0
        var sumSq = 0.0
        for i in 0..<n {
            let v = Double(gray[i])
            sum += v
            sumSq += v * v
        }
        let mean = sum / Double(n)
        return max(0, sumSq / Double(n) - mean * mean).squareRoot()
    }

    /// Vùng [x0,x1) x [y0,y1) trong buffer có `stride` pixel mỗi hàng; chỉ tính pixel trong (bỏ viền 1 pixel).
    private static func laplacianVariance(gray: [UInt8], stride: Int, x0: Int, y0: Int, x1: Int, y1: Int) -> Double? {
        guard x0 >= 0, y0 >= 0, x1 <= stride, x1 - x0 >= 3, y1 - y0 >= 3, gray.count >= y1 * stride else {
            return nil
        }
        var sum = 0.0
        var sumSq = 0.0
        var n = 0.0
        for y in (y0 + 1)..<(y1 - 1) {
            for x in (x0 + 1)..<(x1 - 1) {
                let i = y * stride + x
                let l = Double(gray[i - stride]) + Double(gray[i + stride])
                    + Double(gray[i - 1]) + Double(gray[i + 1])
                    - 4.0 * Double(gray[i])
                sum += l
                sumSq += l * l
                n += 1
            }
        }
        guard n > 0 else { return nil }
        let mean = sum / n
        return max(0, sumSq / n - mean * mean)
    }
}
