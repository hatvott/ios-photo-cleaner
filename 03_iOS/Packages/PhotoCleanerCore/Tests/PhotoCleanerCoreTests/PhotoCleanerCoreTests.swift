import XCTest
@testable import PhotoCleanerCore

// MARK: - Ảnh tổng hợp (xác định, không phụ thuộc file ngoài)

/// Ảnh nhiễu xám vuông, giá trị trong [lo, hi], sinh bằng LCG theo seed.
private func noiseImage(seed: UInt64, side: Int, lo: Int = 40, hi: Int = 200) -> [UInt8] {
    var s = seed
    var px = [UInt8](repeating: 0, count: side * side)
    for i in 0..<px.count {
        s = s &* 6364136223846793005 &+ 1442695040888963407
        let r = Int((s >> 33) % UInt64(hi - lo + 1))
        px[i] = UInt8(lo + r)
    }
    return px
}

/// Làm mờ trung bình 3x3 (biên kẹp), lặp `passes` lần.
private func boxBlur(_ src: [UInt8], side: Int, passes: Int) -> [UInt8] {
    var cur = src
    for _ in 0..<passes {
        var next = cur
        for y in 0..<side {
            for x in 0..<side {
                var sum = 0
                for dy in -1...1 {
                    for dx in -1...1 {
                        let yy = min(side - 1, max(0, y + dy))
                        let xx = min(side - 1, max(0, x + dx))
                        sum += Int(cur[yy * side + xx])
                    }
                }
                next[y * side + x] = UInt8(sum / 9)
            }
        }
        cur = next
    }
    return cur
}

private func item(_ id: String, hash: UInt64, t: Double? = nil, pixels: Int = 1000) -> GroupItem {
    GroupItem(
        id: id, hash: hash,
        date: t.map { Date(timeIntervalSince1970: $0) },
        pixelWidth: pixels, pixelHeight: 1
    )
}

// MARK: - pHash

final class PerceptualHashTests: XCTestCase {
    func testHammingBasics() {
        XCTAssertEqual(PerceptualHash.hamming(0, 0), 0)
        XCTAssertEqual(PerceptualHash.hamming(0, UInt64.max), 64)
        XCTAssertEqual(PerceptualHash.hamming(0b1010, 0b0110), 2)
    }

    func testInvalidInputReturnsNil() {
        XCTAssertNil(PerceptualHash.compute(gray: [], width: 0, height: 0))
        XCTAssertNil(PerceptualHash.compute(gray: [1, 2, 3], width: 4, height: 4))
    }

    func testIdenticalImagesHaveZeroDistance() {
        let a = noiseImage(seed: 1, side: 64)
        let h1 = PerceptualHash.compute(gray: a, width: 64, height: 64)
        let h2 = PerceptualHash.compute(gray: a, width: 64, height: 64)
        XCTAssertNotNil(h1)
        XCTAssertEqual(h1, h2)
    }

    func testBrightnessShiftGivesSmallDistance() throws {
        let a = noiseImage(seed: 1, side: 64)
        let brighter = a.map { UInt8(Int($0) + 10) } // giá trị gốc <= 200 nên không bị kẹp
        let h1 = try XCTUnwrap(PerceptualHash.compute(gray: a, width: 64, height: 64))
        let h2 = try XCTUnwrap(PerceptualHash.compute(gray: brighter, width: 64, height: 64))
        XCTAssertLessThanOrEqual(PerceptualHash.hamming(h1, h2), 3)
    }

    func testDifferentImagesGiveLargeDistance() throws {
        let a = noiseImage(seed: 1, side: 64)
        let b = noiseImage(seed: 2, side: 64)
        let h1 = try XCTUnwrap(PerceptualHash.compute(gray: a, width: 64, height: 64))
        let h2 = try XCTUnwrap(PerceptualHash.compute(gray: b, width: 64, height: 64))
        XCTAssertGreaterThanOrEqual(PerceptualHash.hamming(h1, h2), 16)
    }

    func testNonSquareInputWorks() {
        let px = noiseImage(seed: 3, side: 60)
        // coi 3600 pixel như 90 x 40
        XCTAssertNotNil(PerceptualHash.compute(gray: px, width: 90, height: 40))
    }
}

// MARK: - Độ nét

final class BlurMetricTests: XCTestCase {
    func testSharpImageScoresHigherThanBoxBlurred() throws {
        let sharp = noiseImage(seed: 7, side: 64)
        let blurred = boxBlur(sharp, side: 64, passes: 2)
        let s = try XCTUnwrap(BlurMetric.laplacianVariance(gray: sharp, width: 64, height: 64))
        let b = try XCTUnwrap(BlurMetric.laplacianVariance(gray: blurred, width: 64, height: 64))
        XCTAssertGreaterThan(s, b * 2)
    }

    func testFlatImageHasZeroScoreAndContrast() throws {
        let flat = [UInt8](repeating: 128, count: 64 * 64)
        let r = try XCTUnwrap(BlurMetric.analyze(gray: flat, width: 64, height: 64))
        XCTAssertEqual(r.wholeImageScore, 0, accuracy: 1e-9)
        XCTAssertEqual(r.contrast, 0, accuracy: 1e-9)
    }

    func testSharpestCellBeatsWholeWhenOnlyOneCellIsSharp() throws {
        // Nền phẳng, chỉ ô giữa có nhiễu.
        let side = 90
        var px = [UInt8](repeating: 128, count: side * side)
        let noise = noiseImage(seed: 9, side: 30)
        for y in 0..<30 {
            for x in 0..<30 {
                px[(30 + y) * side + (30 + x)] = noise[y * 30 + x]
            }
        }
        let r = try XCTUnwrap(BlurMetric.analyze(gray: px, width: side, height: side, grid: 3))
        XCTAssertGreaterThan(r.sharpestCellScore, r.wholeImageScore)
    }

    func testTooSmallImageReturnsNil() {
        XCTAssertNil(BlurMetric.analyze(gray: [1, 2, 3, 4], width: 2, height: 2))
    }
}

// MARK: - Nhóm trùng / giống

final class GrouperTests: XCTestCase {
    func testDuplicateGrouperIsNotTransitive() {
        // A-B = 4 bit, B-C = 4 bit, A-C = 8 bit; ngưỡng 5. A là đại diện (cùng chất lượng, id nhỏ nhất).
        let a = item("A", hash: 0b0000_0000)
        let b = item("B", hash: 0b0000_1111)
        let c = item("C", hash: 0b1111_1111)
        let groups = DuplicateGrouper.group(
            items: [a, b, c], maxHamming: 5, maxDistance: 1.0,
            distance: { _, _ in 0.1 }
        )
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].representativeId, "A")
        XCTAssertEqual(groups[0].members.map { $0.id }, ["B"])
        XCTAssertFalse(groups.contains { Set($0.allIds) == ["A", "B", "C"] })
    }

    func testDuplicateGrouperRequiresConfirmation() {
        let a = item("A", hash: 0)
        let b = item("B", hash: 1)
        let rejected = DuplicateGrouper.group(
            items: [a, b], maxHamming: 5, maxDistance: 0.5,
            distance: { _, _ in 0.9 }
        )
        XCTAssertTrue(rejected.isEmpty)
        let missing = DuplicateGrouper.group(
            items: [a, b], maxHamming: 5, maxDistance: 0.5,
            distance: { _, _ in nil }
        )
        XCTAssertTrue(missing.isEmpty)
    }

    func testDuplicateKeeperPrefersHigherResolution() {
        let small = item("A", hash: 0, pixels: 1000)
        let big = item("B", hash: 0, pixels: 4000)
        let groups = DuplicateGrouper.group(
            items: [small, big], maxHamming: 5, maxDistance: 1.0,
            distance: { _, _ in 0 }
        )
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].keeperId, "B")
    }

    func testDuplicateCandidateIds() {
        let ids = DuplicateGrouper.candidateIds(
            items: [item("A", hash: 0), item("B", hash: 1), item("C", hash: UInt64.max)],
            maxHamming: 5
        )
        XCTAssertEqual(ids, ["A", "B"])
    }

    func testSimilarGrouperRespectsTimeWindow() {
        let items = [
            item("P1", hash: 0, t: 0),
            item("P2", hash: 0, t: 60),
            item("P3", hash: 0, t: 200)
        ]
        let groups = SimilarGrouper.group(
            items: items, windowSeconds: 120, maxDistance: 1.0,
            distance: { _, _ in 0.1 }
        )
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(Set(groups[0].allIds), ["P1", "P2"])
    }

    func testSimilarGrouperDoesNotChainAcrossWindow() {
        // P1-P2 cách 100 s, P2-P3 cách 100 s, P1-P3 cách 200 s: P3 không vào nhóm của P1.
        let items = [
            item("P1", hash: 0, t: 0),
            item("P2", hash: 0, t: 100),
            item("P3", hash: 0, t: 200)
        ]
        let groups = SimilarGrouper.group(
            items: items, windowSeconds: 120, maxDistance: 1.0,
            distance: { _, _ in 0.1 }
        )
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(Set(groups[0].allIds), ["P1", "P2"])
    }

    func testSimilarGrouperSkipsExcludedAndUndatedItems() {
        let items = [
            item("P1", hash: 0, t: 0),
            item("P2", hash: 0, t: 10),
            item("P3", hash: 0, t: nil)
        ]
        let groups = SimilarGrouper.group(
            items: items, windowSeconds: 120, maxDistance: 1.0,
            excluding: ["P2"], distance: { _, _ in 0.1 }
        )
        XCTAssertTrue(groups.isEmpty)
    }

    func testSimilarCandidateIds() {
        let ids = SimilarGrouper.candidateIds(
            items: [item("P1", hash: 0, t: 0), item("P2", hash: 0, t: 50), item("P3", hash: 0, t: 1000)],
            windowSeconds: 120
        )
        XCTAssertEqual(ids, ["P1", "P2"])
    }
}

// MARK: - Thresholds

final class ThresholdsTests: XCTestCase {
    func testFallbackRoundTripsThroughJSON() throws {
        let data = try JSONEncoder().encode(Thresholds.fallback)
        let decoded = try Thresholds.decode(from: data)
        XCTAssertEqual(decoded, Thresholds.fallback)
        XCTAssertEqual(decoded.algorithmVersion, 1)
    }

    func testDecodeFailsOnMissingFields() {
        XCTAssertThrowsError(try Thresholds.decode(from: Data("{}".utf8)))
    }
}
