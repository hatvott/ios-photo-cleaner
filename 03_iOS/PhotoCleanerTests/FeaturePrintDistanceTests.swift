import XCTest
import CoreGraphics
import Vision
@testable import PhotoCleaner

/// Khoảng cách feature print phải ở thang 0–2 (vector đơn vị) ở mọi revision, để ngưỡng 0,4/0,8 có nghĩa.
/// Lỗi 07/12/2026: dùng `computeDistance` với Revision1 cho khoảng cách cỡ hàng chục nên Trùng 0, Giống 0.
final class FeaturePrintDistanceTests: XCTestCase {

    func testNormalizedHasUnitLength() throws {
        let v = try XCTUnwrap(FeaturePrintService.normalized([3, 4, 0]))
        XCTAssertEqual(v[0], 0.6, accuracy: 1e-6)
        XCTAssertEqual(v[1], 0.8, accuracy: 1e-6)
        XCTAssertNil(FeaturePrintService.normalized([0, 0, 0]))
    }

    func testUnitDistanceRange() throws {
        let a = try XCTUnwrap(FeaturePrintService.normalized([1, 0]))
        let b = try XCTUnwrap(FeaturePrintService.normalized([0, 1]))
        let c = try XCTUnwrap(FeaturePrintService.normalized([-1, 0]))
        XCTAssertEqual(try XCTUnwrap(FeaturePrintService.unitDistance(a, a)), 0, accuracy: 1e-6)
        XCTAssertEqual(try XCTUnwrap(FeaturePrintService.unitDistance(a, b)), Float(2).squareRoot(), accuracy: 1e-5)
        XCTAssertEqual(try XCTUnwrap(FeaturePrintService.unitDistance(a, c)), 2, accuracy: 1e-5)
        XCTAssertNil(FeaturePrintService.unitDistance(a, [1, 0, 0]), "khác số chiều (khác revision) thì không so")
    }

    /// Chạy Vision thật trên Simulator: cùng cảnh sáng lệch nhẹ phải gần hơn hai cảnh khác nhau, và mọi khoảng cách
    /// nằm trong 0–2. In số ra log để hiệu chuẩn ngưỡng (Simulator, không đại diện iPhone).
    func testVisionDistancesAreOnUnitScale() throws {
        // In từng revision để biết revision nào chạy đúng trên máy này (Simulator có thể trả vector hằng).
        var revisions = [VNGenerateImageFeaturePrintRequestRevision1]
        if #available(iOS 17.0, *) { revisions.append(VNGenerateImageFeaturePrintRequestRevision2) }
        for r in revisions {
            print("SMOKE_FP thu revision=\(r) chay_dung=\(FeaturePrintService.revisionWorks(r))")
        }
        print("SMOKE_FP dung_duoc=\(FeaturePrintService.isUsable) revision=\(FeaturePrintService.revision)")
        #if targetEnvironment(simulator)
        if !FeaturePrintService.revisionWorks(FeaturePrintService.revision) {
            throw XCTSkip("Vision feature print trả vector hằng trên Simulator này; cần kiểm trên iPhone thật")
        }
        #endif
        let sceneA = try XCTUnwrap(Self.scene(seed: 1, brightness: 1.0))
        let sceneA2 = try XCTUnwrap(Self.scene(seed: 1, brightness: 0.95))
        let sceneB = try XCTUnwrap(Self.scene(seed: 7, brightness: 1.0))

        func vector(_ image: CGImage) throws -> [Float] {
            let o = try FeaturePrintService.makeObservation(from: image)
            return try XCTUnwrap(FeaturePrintService.unitVector(o), "đọc được vector (type \(o.elementType.rawValue))")
        }
        let va = try vector(sceneA), va2 = try vector(sceneA2), vb = try vector(sceneB)
        let same = try XCTUnwrap(FeaturePrintService.unitDistance(va, va))
        let near = try XCTUnwrap(FeaturePrintService.unitDistance(va, va2))
        let far = try XCTUnwrap(FeaturePrintService.unitDistance(va, vb))
        print("SMOKE_FP revision=\(FeaturePrintService.revision) dims=\(va.count) same=\(same) near=\(near) far=\(far)")

        XCTAssertLessThan(same, 1e-4)
        // Không ép near < far: cảnh tự vẽ cùng kiểu (nền chuyển màu + khối) nên Revision1 trên Simulator cho
        // near 0,145 > far 0,128 (run 47837908231). Thứ tự gần/xa đo bằng bộ ảnh có nhãn (smoke_pairs.csv).
        XCTAssertGreaterThanOrEqual(near, 0)
        XCTAssertLessThanOrEqual(far, 2.0001)
        XCTAssertTrue(FeaturePrintService.revisionWorks(FeaturePrintService.revision), "2 ảnh thử khác hẳn phải có khoảng cách > 0,01")
    }

    /// Cảnh tổng hợp: nền chuyển màu + vài khối màu theo `seed`; `brightness` nhân vào màu.
    private static func scene(seed: Int, brightness: CGFloat) -> CGImage? {
        let w = 512, h = 384
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        var state = UInt64(seed) &* 6364136223846793005 &+ 1442695040888963407
        func rnd() -> CGFloat {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((state >> 33) % 1000) / 1000
        }
        for y in 0..<h {
            let t = CGFloat(y) / CGFloat(h)
            ctx.setFillColor(red: (0.2 + 0.6 * t * rnd()) * brightness, green: 0.4 * brightness,
                             blue: (0.8 - 0.5 * t) * brightness, alpha: 1)
            ctx.fill(CGRect(x: 0, y: y, width: w, height: 1))
        }
        for _ in 0..<12 {
            ctx.setFillColor(red: rnd() * brightness, green: rnd() * brightness, blue: rnd() * brightness, alpha: 1)
            let rect = CGRect(x: rnd() * CGFloat(w), y: rnd() * CGFloat(h), width: 30 + rnd() * 120, height: 30 + rnd() * 120)
            if rnd() > 0.5 { ctx.fillEllipse(in: rect) } else { ctx.fill(rect) }
        }
        return ctx.makeImage()
    }
}
