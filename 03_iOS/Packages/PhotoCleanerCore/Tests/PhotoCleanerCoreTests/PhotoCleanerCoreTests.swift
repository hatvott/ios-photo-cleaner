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
        XCTAssertEqual(decoded.algorithmVersion, 2)
    }

    func testDecodeFailsOnMissingFields() {
        XCTAssertThrowsError(try Thresholds.decode(from: Data("{}".utf8)))
    }
}

// MARK: - Bổ sung Đợt 1: xoay, viền cắt, mờ chuẩn hóa, vùng biên, ảnh giữ, video/chụp màn hình cũ

/// Xoay ảnh vuông 90 độ theo chiều kim đồng hồ (cùng quy ước với PerceptualHash.rotateClockwise).
private func rotateCW(_ px: [UInt8], side: Int) -> [UInt8] {
    var out = [UInt8](repeating: 0, count: side * side)
    for y in 0..<side {
        for x in 0..<side { out[y * side + x] = px[(side - 1 - x) * side + y] }
    }
    return out
}

/// Phóng gấp đôi bằng lặp pixel.
private func upscale2x(_ px: [UInt8], side: Int) -> [UInt8] {
    let n = side * 2
    var out = [UInt8](repeating: 0, count: n * n)
    for y in 0..<n {
        for x in 0..<n { out[y * n + x] = px[(y / 2) * side + (x / 2)] }
    }
    return out
}

private func cropCenter(_ px: [UInt8], side: Int, inset: Int) -> [UInt8] {
    let n = side - 2 * inset
    var out = [UInt8](repeating: 0, count: n * n)
    for y in 0..<n {
        for x in 0..<n { out[y * n + x] = px[(y + inset) * side + (x + inset)] }
    }
    return out
}

private func variants(_ px: [UInt8], side: Int) throws -> PerceptualHash.Variants {
    try XCTUnwrap(PerceptualHash.computeVariants(gray: px, width: side, height: side))
}

private func gItem(
    _ id: String, _ v: PerceptualHash.Variants? = nil, hash: UInt64 = 0,
    pixels: Int = 1000, sharp: Double = 0, fav: Bool = false, t: Double? = nil, bytes: Int64 = 0
) -> GroupItem {
    GroupItem(
        id: id, hash: v?.base ?? hash, date: t.map { Date(timeIntervalSince1970: $0) },
        pixelWidth: pixels, pixelHeight: 1, sharpness: sharp, byteSize: bytes, isFavorite: fav,
        rotatedHashes: v?.rotated ?? [], cropHash: v?.crop
    )
}

final class RotationAndCropTests: XCTestCase {
    func testRotatedVariantsEqualHashOfTrulyRotatedImage() throws {
        let a = noiseImage(seed: 21, side: 64)
        let va = try variants(a, side: 64)
        var cur = a
        for k in 1...3 {
            cur = rotateCW(cur, side: 64)
            let direct = try XCTUnwrap(PerceptualHash.compute(gray: cur, width: 64, height: 64))
            XCTAssertEqual(va.rotated[k - 1], direct, "xoay \(k * 90) độ")
        }
        XCTAssertEqual(va.base, PerceptualHash.compute(gray: a, width: 64, height: 64))
    }

    func testMatcherFindsRotatedImageAndReportsTurns() throws {
        let a = noiseImage(seed: 22, side: 64)
        let rotated90 = rotateCW(a, side: 64)
        let ia = gItem("A", try variants(a, side: 64))
        let ib = gItem("B", try variants(rotated90, side: 64))
        // B là A xoay 90 CW; để B khớp A cần xoay B thêm 270 CW (3 lần).
        let m = HashMatcher.matches(ia, ib, maxHamming: 5, variantMaxHamming: 5)
        XCTAssertFalse(m.contains { $0.kind == .direct })
        XCTAssertTrue(m.contains { $0.kind == .rotated && $0.quarterTurns == 3 && $0.hamming == 0 })
    }

    func testRotatedPairIsNotCandidateWhenRotationsDisabled() throws {
        let a = noiseImage(seed: 23, side: 64)
        let ia = GroupItem(id: "A", hash: try variants(a, side: 64).base, date: nil, pixelWidth: 1, pixelHeight: 1)
        let ib = GroupItem(
            id: "B", hash: try variants(rotateCW(a, side: 64), side: 64).base, date: nil, pixelWidth: 1, pixelHeight: 1
        )
        XCTAssertTrue(DuplicateGrouper.candidateIds(items: [ia, ib], maxHamming: 5).isEmpty)
    }

    func testRotatedDuplicateNeedsRotatedConfirmationAndIsReported() throws {
        let a = noiseImage(seed: 24, side: 64)
        let ia = gItem("A", try variants(a, side: 64), pixels: 4000)
        let ib = gItem("B", try variants(rotateCW(a, side: 64), side: 64), pixels: 1000)
        let cands = DuplicateGrouper.candidates(items: [ia, ib], maxHamming: 5, variantMaxHamming: 5)
        XCTAssertEqual(cands.ids, ["A", "B"])
        XCTAssertEqual(cands.rotatedRequests, [RotatedRef(id: "B", quarterTurns: 3)])

        // Feature print ở hướng gốc rất xa, chỉ hướng xoay đúng mới gần: nhóm phải dùng hướng xoay.
        let groups = DuplicateGrouper.group(
            items: [ia, ib], maxHamming: 5, variantMaxHamming: 5, maxDistance: 0.4,
            distance: { _, _, turns in turns == 3 ? 0.05 : 0.9 }
        )
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].keeperId, "A")
        let m = try XCTUnwrap(groups[0].members.first)
        XCTAssertEqual(m.matchKind, .rotated)
        XCTAssertEqual(m.quarterTurns, 3)

        // Không có ảnh xoay xác nhận (provider chỉ biết hướng gốc) thì không thành nhóm.
        let none = DuplicateGrouper.group(
            items: [ia, ib], maxHamming: 5, maxDistance: 0.4, distance: { _, _ in 0.9 }
        )
        XCTAssertTrue(none.isEmpty)
    }

    func testCroppedBorderCandidate() throws {
        let side = 100
        let a = noiseImage(seed: 25, side: side)
        let cropped = cropCenter(a, side: side, inset: 10) // 10% mỗi cạnh, khớp cropInsetFraction
        let va = try variants(a, side: side)
        let vb = try variants(cropped, side: 80)
        XCTAssertNotNil(va.crop)
        let ia = gItem("A", va, pixels: 4000)
        let ib = gItem("B", vb, pixels: 1000)
        let m = HashMatcher.matches(ia, ib, maxHamming: 5, variantMaxHamming: 5)
        XCTAssertTrue(m.contains { $0.kind == .cropped && $0.hamming == 0 })
        // Hash gốc của hai ảnh khác hẳn: không có viền cắt thì không thành ứng viên.
        XCTAssertGreaterThan(PerceptualHash.hamming(va.base, vb.base), 5)
    }

    func testCropReturnsNilForTinyImage() {
        let tiny = noiseImage(seed: 26, side: 30)
        XCTAssertNil(PerceptualHash.computeCrop(gray: tiny, width: 30, height: 30))
    }

    func testCandidateAndMatchesAgree() throws {
        let a = noiseImage(seed: 27, side: 64)
        let items = [
            gItem("A", try variants(a, side: 64), pixels: 3000),
            gItem("B", try variants(rotateCW(a, side: 64), side: 64), pixels: 2000),
            gItem("C", try variants(noiseImage(seed: 99, side: 64), side: 64), pixels: 1000)
        ]
        let ids = DuplicateGrouper.candidateIds(items: items, maxHamming: 4, variantMaxHamming: 4)
        XCTAssertEqual(ids, ["A", "B"])
    }
}

final class NormalizedBlurTests: XCTestCase {
    func testScoreDoesNotDependOnThumbnailSize() throws {
        // 256 và bản phóng 2x (512) phải cho cùng điểm vì cùng thu về 128x128.
        let small = noiseImage(seed: 31, side: 256)
        let big = upscale2x(small, side: 256)
        let a = try XCTUnwrap(BlurMetric.analyzeNormalized(gray: small, width: 256, height: 256))
        let b = try XCTUnwrap(BlurMetric.analyzeNormalized(gray: big, width: 512, height: 512))
        XCTAssertEqual(a.sharpestCellScore, b.sharpestCellScore, accuracy: 1e-9)
        XCTAssertEqual(a.wholeImageScore, b.wholeImageScore, accuracy: 1e-9)
        // Không chuẩn hóa thì hai cỡ cho điểm khác nhau xa (chứng minh lỗi cũ có thật).
        let raw512 = try XCTUnwrap(BlurMetric.analyze(gray: big, width: 512, height: 512))
        XCTAssertNotEqual(raw512.wholeImageScore, a.wholeImageScore, accuracy: 1)
    }

    func testBlurredImageStillScoresLowerAfterNormalizing() throws {
        let sharp = noiseImage(seed: 32, side: 256)
        let blurred = boxBlur(sharp, side: 256, passes: 3)
        let s = try XCTUnwrap(BlurMetric.analyzeNormalized(gray: sharp, width: 256, height: 256))
        let b = try XCTUnwrap(BlurMetric.analyzeNormalized(gray: blurred, width: 256, height: 256))
        XCTAssertGreaterThan(s.sharpestCellScore, b.sharpestCellScore * 2)
    }

    func testBlurRuleRespectsContrast() {
        XCTAssertTrue(BlurRule.isBlurryCandidate(score: 100, contrast: 30, limit: 250, minContrast: 12))
        XCTAssertFalse(BlurRule.isBlurryCandidate(score: 100, contrast: 5, limit: 250, minContrast: 12))
        XCTAssertFalse(BlurRule.isBlurryCandidate(score: 250, contrast: 30, limit: 250, minContrast: 12))
    }
}

final class SelectionPolicyTests: XCTestCase {
    private let policy = SelectionPolicy(borderlineMargin: 0.25)

    func testBorderlineBoundariesAtMost() {
        // limit 0,4 margin 0,25: sát ngưỡng khi > 0,30.
        XCTAssertFalse(policy.isBorderlineAtMost(0.29, limit: 0.4))
        XCTAssertTrue(policy.isBorderlineAtMost(0.31, limit: 0.4))
        XCTAssertTrue(policy.isBorderlineAtMost(0.4, limit: 0.4))
    }

    func testBorderlineBoundariesAtLeast() {
        // limit 100 margin 0,25: sát ngưỡng khi < 125.
        XCTAssertTrue(policy.isBorderlineAtLeast(100, limit: 100))
        XCTAssertTrue(policy.isBorderlineAtLeast(124, limit: 100))
        XCTAssertFalse(policy.isBorderlineAtLeast(126, limit: 100))
    }

    func testMarginIsClamped() {
        XCTAssertEqual(SelectionPolicy(borderlineMargin: -1).borderlineMargin, 0)
        XCTAssertEqual(SelectionPolicy(borderlineMargin: 5).borderlineMargin, 0.9)
    }

    private func group(_ members: [(String, Float, MatchKind)], keeper: String = "K") -> PhotoGroup {
        PhotoGroup(
            representativeId: keeper, keeperId: keeper,
            members: members.map { GroupMember(id: $0.0, hamming: 1, distance: $0.1, matchKind: $0.2) }
        )
    }

    func testGroupDecisionsNeverPreselectBorderlineKeeperOrFavorite() {
        let g = group([
            ("sure", 0.10, .direct),
            ("edge", 0.35, .direct),      // > 0,30: vùng biên
            ("rot", 0.05, .rotated),
            ("crop", 0.05, .cropped),
            ("fav", 0.05, .direct)
        ])
        let d = policy.decideGroup(g, maxDistance: 0.4, favorites: ["fav"], autoSelect: true)
        let byId = Dictionary(uniqueKeysWithValues: d.map { ($0.id, $0) })
        XCTAssertEqual(d.first?.id, "K")
        XCTAssertEqual(byId["K"]?.reason, .keeper)
        XCTAssertEqual(byId["K"]?.preselected, false)
        XCTAssertEqual(byId["sure"]?.preselected, true)
        XCTAssertEqual(byId["sure"]?.reason, .confident)
        XCTAssertEqual(byId["edge"]?.preselected, false)
        XCTAssertEqual(byId["edge"]?.isBorderline, true)
        XCTAssertEqual(byId["edge"]?.reason, .nearThreshold)
        XCTAssertEqual(byId["rot"]?.reason, .rotatedMatch)
        XCTAssertEqual(byId["rot"]?.preselected, false)
        XCTAssertEqual(byId["crop"]?.reason, .croppedMatch)
        XCTAssertEqual(byId["fav"]?.reason, .favorite)
        XCTAssertEqual(byId["fav"]?.preselected, false)
    }

    func testGroupAutoSelectOffSelectsNothing() {
        let g = group([("a", 0.05, .direct)])
        let d = policy.decideGroup(g, maxDistance: 0.4, favorites: [], autoSelect: false)
        XCTAssertFalse(d.contains { $0.preselected })
        XCTAssertEqual(d.first { $0.id == "a" }?.reason, .autoSelectOff)
    }

    func testSimilarRepresentativeThatIsNotKeeperUsesKeeperDistance() {
        // Nhóm giống: ảnh đại diện R, ảnh giữ là thành viên M có khoảng cách sát ngưỡng -> R cũng là vùng biên.
        let g = PhotoGroup(
            representativeId: "R", keeperId: "M",
            members: [GroupMember(id: "M", hamming: 0, distance: 0.7)]
        )
        let d = policy.decideGroup(g, maxDistance: 0.8, favorites: [], autoSelect: true)
        XCTAssertEqual(d.first?.id, "M")
        XCTAssertEqual(d.first { $0.id == "R" }?.reason, .nearThreshold)
        XCTAssertEqual(d.first { $0.id == "R" }?.preselected, false)
    }

    func testScalarDecisionBlur() {
        // Ngưỡng 250, margin 0,25: chắc chắn mờ khi <= 187,5.
        let sure = policy.decideScalar(id: "a", value: 100, limit: 250, direction: .atMost, autoSelect: true)
        XCTAssertTrue(sure.preselected)
        let edge = policy.decideScalar(id: "b", value: 240, limit: 250, direction: .atMost, autoSelect: true)
        XCTAssertFalse(edge.preselected)
        XCTAssertTrue(edge.isBorderline)
        let keeper = policy.decideScalar(
            id: "c", value: 100, limit: 250, direction: .atMost, protectedAsKeeper: true, autoSelect: true
        )
        XCTAssertEqual(keeper.reason, .keeperElsewhere)
        XCTAssertFalse(keeper.preselected)
        let fav = policy.decideScalar(
            id: "d", value: 100, limit: 250, direction: .atMost, isFavorite: true, autoSelect: true
        )
        XCTAssertFalse(fav.preselected)
    }

    func testEstimatedValueIsNeverPreselected() {
        let d = policy.decideScalar(
            id: "v", value: 900_000_000, limit: 52_428_800, direction: .atLeast,
            valueIsEstimate: true, autoSelect: true
        )
        XCTAssertFalse(d.preselected)
        XCTAssertEqual(d.reason, .estimatedSize)
    }
}

final class KeeperRuleTests: XCTestCase {
    private func best(_ items: [GroupItem]) -> String {
        items.sorted { $0.isBetterKeeper(than: $1) }.first!.id
    }

    func testFavoriteBeatsResolution() {
        XCTAssertEqual(best([gItem("big", pixels: 9000), gItem("fav", pixels: 100, fav: true)]), "fav")
    }

    func testResolutionBeatsSharpness() {
        XCTAssertEqual(best([gItem("sharp", pixels: 100, sharp: 900), gItem("big", pixels: 200, sharp: 10)]), "big")
    }

    func testSharpnessBeatsDateWhenResolutionEqual() {
        XCTAssertEqual(best([gItem("new", sharp: 10, t: 200), gItem("sharp", sharp: 20, t: 100)]), "sharp")
    }

    func testRecompressedOrBrightenedCopyDoesNotBeatLargerOriginal() {
        // Đo bộ tổng hợp: bản jpeg50 có điểm nét +1%, bản tăng sáng +34% so ảnh gốc; cùng bậc nét thì dung lượng quyết định.
        let original = gItem("goc", sharp: 300, bytes: 900_000)
        XCTAssertEqual(best([gItem("jpeg50", sharp: 303, bytes: 250_000), original]), "goc")
        XCTAssertEqual(best([gItem("sang", sharp: 402, bytes: 700_000), original]), "goc")
        XCTAssertEqual(gItem("x", sharp: 303, bytes: 1).sharpnessTier, original.sharpnessTier)
        // Ảnh mờ rõ (điểm nét kém hơn 2 lần) vẫn thua dù dung lượng lớn hơn.
        XCTAssertEqual(best([gItem("mo", sharp: 100, bytes: 2_000_000), original]), "goc")
        // Chưa có điểm nét thì xếp sau ảnh đã có điểm.
        XCTAssertEqual(best([gItem("chua_do", bytes: 2_000_000), original]), "goc")
    }

    func testNewerDateWinsThenSizeThenId() {
        XCTAssertEqual(best([gItem("old", t: 100), gItem("new", t: 200)]), "new")
        XCTAssertEqual(best([gItem("small", t: 100, bytes: 1), gItem("large", t: 100, bytes: 5)]), "large")
        XCTAssertEqual(best([gItem("b"), gItem("a")]), "a")
        // Có ngày thắng không có ngày.
        XCTAssertEqual(best([gItem("none"), gItem("dated", t: 1)]), "dated")
    }

    func testKeeperReasonFollowsCriteriaOrder() {
        let fav = gItem("a", pixels: 100, fav: true)
        let big = gItem("b", pixels: 900)
        XCTAssertEqual(fav.keeperReason(against: [big]), .favorite)
        XCTAssertEqual(big.keeperReason(against: [gItem("c", pixels: 100)]), .resolution)
        XCTAssertEqual(gItem("d", sharp: 9).keeperReason(against: [gItem("e", sharp: 1)]), .sharpness)
        XCTAssertEqual(gItem("f", t: 200).keeperReason(against: [gItem("g", t: 100)]), .newer)
        XCTAssertEqual(gItem("h", bytes: 9).keeperReason(against: [gItem("i", bytes: 1)]), .fileSize)
        XCTAssertEqual(gItem("a").keeperReason(against: [gItem("b")]), .tieBreak)
        XCTAssertEqual(gItem("a").keeperReason(against: []), .tieBreak)
    }

    func testGroupKeeperIsFavoriteEvenIfLowerResolution() {
        let groups = DuplicateGrouper.group(
            items: [gItem("big", hash: 0, pixels: 5000), gItem("fav", hash: 0, pixels: 100, fav: true)],
            maxHamming: 5, maxDistance: 1, distance: { _, _ in 0 }
        )
        XCTAssertEqual(groups.first?.keeperId, "fav")
    }
}

final class ScreenshotVideoRuleTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 100 * 86_400)

    func testOldScreenshotBoundary() {
        let exactly30 = Date(timeIntervalSince1970: 70 * 86_400)
        let almost30 = Date(timeIntervalSince1970: 70 * 86_400 + 1)
        XCTAssertTrue(ScreenshotRule.isOld(date: exactly30, now: now, olderThanDays: 30))
        XCTAssertFalse(ScreenshotRule.isOld(date: almost30, now: now, olderThanDays: 30))
        XCTAssertFalse(ScreenshotRule.isOld(date: nil, now: now, olderThanDays: 30))
    }

    func testFutureDateHasZeroAge() {
        XCTAssertEqual(ScreenshotRule.ageDays(of: Date(timeIntervalSince1970: 200 * 86_400), now: now), 0)
    }

    func testOldScreenshotNearThresholdIsNotPreselected() {
        let policy = SelectionPolicy(borderlineMargin: 0.25)
        // 31 ngày: qua ngưỡng 30 nhưng < 37,5 -> vùng biên. 60 ngày: chắc chắn.
        XCTAssertFalse(policy.decideScalar(id: "a", value: 31, limit: 30, direction: .atLeast, autoSelect: true).preselected)
        XCTAssertTrue(policy.decideScalar(id: "b", value: 60, limit: 30, direction: .atLeast, autoSelect: true).preselected)
    }

    func testLargeVideoThresholdAndFloor() {
        XCTAssertEqual(LargeVideoRule.defaultMinBytes, 52_428_800)
        XCTAssertTrue(LargeVideoRule.isLarge(bytes: 52_428_800, minBytes: LargeVideoRule.defaultMinBytes))
        XCTAssertFalse(LargeVideoRule.isLarge(bytes: 52_428_799, minBytes: LargeVideoRule.defaultMinBytes))
        XCTAssertEqual(LargeVideoRule.clampedMinBytes(1), LargeVideoRule.floorMinBytes)
    }

    func testSizeEstimatorIsMonotonic() {
        XCTAssertGreaterThan(
            SizeEstimator.imageBytes(pixelWidth: 4000, pixelHeight: 3000),
            SizeEstimator.imageBytes(pixelWidth: 2000, pixelHeight: 1500)
        )
        XCTAssertGreaterThan(
            SizeEstimator.videoBytes(duration: 60, pixelWidth: 1920, pixelHeight: 1080),
            SizeEstimator.videoBytes(duration: 30, pixelWidth: 1920, pixelHeight: 1080)
        )
        XCTAssertEqual(SizeEstimator.videoBytes(duration: -5, pixelWidth: 10, pixelHeight: 10), 0)
    }
}

final class ThresholdsFileTests: XCTestCase {
    /// thresholds.json trong app phải khớp `Thresholds.fallback` (comment trong Thresholds.swift hứa vậy).
    func testBundledJSONMatchesFallback() throws {
        // .../03_iOS/Packages/PhotoCleanerCore/Tests/PhotoCleanerCoreTests/File.swift -> lên 5 cấp tới 03_iOS
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let json = url.appendingPathComponent("PhotoCleaner/Resources/thresholds.json")
        guard FileManager.default.fileExists(atPath: json.path) else {
            throw XCTSkip("Không thấy thresholds.json tại \(json.path)")
        }
        let decoded = try Thresholds.decode(from: Data(contentsOf: json))
        XCTAssertEqual(decoded, Thresholds.fallback)
    }

    func testAutoSelectDefaults() {
        let a = Thresholds.fallback.autoSelect
        XCTAssertFalse(a.largeVideo)   // video là nội dung riêng, không tự chọn
        XCTAssertFalse(a.screenshot)   // ảnh chụp màn hình còn mới có thể còn dùng
        XCTAssertTrue(a.similar)       // người dùng duyệt 13/12/2026: Giống tích sẵn (ảnh giữ/yêu thích/vùng biên vẫn không tích)
    }
}

// MARK: - Rà soát mã 07/12/2026: gộp nhầm, crash, chặn chi phí

final class ReviewRegressionTests: XCTestCase {
    /// Khoảng cách theo bảng cặp (không phân biệt thứ tự); cặp không có trong bảng = nil.
    private func table(_ d: [Set<String>: Float]) -> DistanceProvider {
        { a, b in d[[a, b]] }
    }

    func testSimilarMemberMustAlsoBeCloseToKeeper() {
        // R (đại diện, sớm nhất), K (độ phân giải cao nhất nên là ảnh giữ), M. R-K và R-M đạt ngưỡng nhưng K-M thì không:
        // M không được vào nhóm (xóa M chỉ còn K, mà K chưa được xác nhận giống M).
        let items = [
            item("R", hash: 0, t: 0, pixels: 1000),
            item("K", hash: 0, t: 10, pixels: 4000),
            item("M", hash: 0, t: 20, pixels: 1000)
        ]
        let groups = SimilarGrouper.group(
            items: items, windowSeconds: 120, maxDistance: 0.8,
            distance: table([["R", "K"]: 0.1, ["R", "M"]: 0.1, ["K", "M"]: 0.9])
        )
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups[0].representativeId, "R")
        XCTAssertEqual(groups[0].keeperId, "K")
        XCTAssertEqual(Set(groups[0].allIds), ["R", "K"])
    }

    func testSimilarMemberCloseToKeeperKeepsWorstDistance() {
        let items = [
            item("R", hash: 0, t: 0, pixels: 1000),
            item("K", hash: 0, t: 10, pixels: 4000),
            item("M", hash: 0, t: 20, pixels: 1000)
        ]
        let groups = SimilarGrouper.group(
            items: items, windowSeconds: 120, maxDistance: 0.8,
            distance: table([["R", "K"]: 0.1, ["R", "M"]: 0.2, ["K", "M"]: 0.6])
        )
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(Set(groups[0].allIds), ["R", "K", "M"])
        XCTAssertEqual(groups[0].members.first { $0.id == "M" }?.distance, 0.6)
    }

    func testSimilarGroupSizeIsCapped() {
        let items = (0..<10).map { item("P\($0)", hash: 0, t: Double($0)) }
        let groups = SimilarGrouper.group(
            items: items, windowSeconds: 120, maxDistance: 1.0, maxGroupSize: 4,
            distance: { _, _ in 0.1 }
        )
        XCTAssertEqual(groups.map { $0.allIds.count }, [4, 4, 2])
    }

    func testSimilarScanPerRepresentativeIsCapped() {
        // Mọi ảnh cùng dấu thời gian: mỗi đại diện chỉ xét tối đa 2 ảnh kề, không quét hết n ảnh.
        let items = (0..<6).map { item("P\($0)", hash: 0, t: 0) }
        var calls = 0
        let groups = SimilarGrouper.group(
            items: items, windowSeconds: 120, maxDistance: 1.0, maxScanPerRepresentative: 2,
            distance: { _, _ in calls += 1; return 0.1 }
        )
        XCTAssertEqual(groups[0].members.count, 2)
        XCTAssertLessThanOrEqual(calls, 6 * 2 * 2)
    }

    func testDuplicateIdInItemsDoesNotGroupWithItself() {
        let groups = DuplicateGrouper.group(
            items: [item("A", hash: 0), item("A", hash: 0)], maxHamming: 5, maxDistance: 1.0,
            distance: { _, _ in 0 }
        )
        XCTAssertTrue(groups.isEmpty)
    }

    func testDecideGroupWithDuplicateMemberIdsDoesNotCrash() {
        let g = PhotoGroup(
            representativeId: "A", keeperId: "A",
            members: [
                GroupMember(id: "B", hamming: 1, distance: 0.1),
                GroupMember(id: "B", hamming: 1, distance: 0.1)
            ]
        )
        let d = SelectionPolicy(borderlineMargin: 0.25)
            .decideGroup(g, maxDistance: 0.4, favorites: [], autoSelect: true)
        XCTAssertEqual(d.map { $0.id }, ["A", "B"])
        XCTAssertTrue(d[0].isKeeper)
        XCTAssertEqual(d.filter { $0.preselected }.count, 1)
    }
}

final class QualityScoreTests: XCTestCase {
    func testEyesOpenBeatsEyesClosed() {
        let open = QualitySignals(face: 0.8, eyesOpen: 1.0, sharpness: 0.7, exposure: 0.8)
        let closed = QualitySignals(face: 0.8, eyesOpen: 0.1, sharpness: 0.7, exposure: 0.8)
        let so = QualityScore.combined(open)!, sc = QualityScore.combined(closed)!
        XCTAssertGreaterThan(so, sc)
        // base = ảnh mắt nhắm (do luật độ phân giải) -> đổi sang ảnh mắt mở.
        XCTAssertEqual(QualityScore.chooseKeeper(base: "closed", ids: ["closed", "open"], favorites: [],
                                                 scores: ["closed": sc, "open": so]), "open")
        XCTAssertEqual(QualityScore.reason(open, over: closed), .eyesOpen)
    }

    func testFavoriteAlwaysKept() {
        XCTAssertEqual(QualityScore.chooseKeeper(base: "fav", ids: ["fav", "x"], favorites: ["fav"],
                                                 scores: ["fav": 0.2, "x": 0.9]), "fav")
        XCTAssertEqual(QualityScore.chooseKeeper(base: "a", ids: ["a", "fav"], favorites: ["fav"],
                                                 scores: ["a": 0.2, "fav": 0.9]), "fav")
    }

    func testSmallDifferenceKeepsBase() {
        XCTAssertEqual(QualityScore.chooseKeeper(base: "a", ids: ["a", "b"], favorites: [],
                                                 scores: ["a": 0.60, "b": 0.65]), "a")
    }

    func testMissingScoreKeepsBase() {
        XCTAssertEqual(QualityScore.chooseKeeper(base: "a", ids: ["a", "b"], favorites: [], scores: ["b": 0.9]), "a")
        // Ảnh đã chỉnh sửa thắng điểm chất lượng, nhưng thua ảnh yêu thích.
        XCTAssertEqual(QualityScore.chooseKeeper(base: "a", ids: ["a", "e"], favorites: [], edited: ["e"], scores: ["a": 0.9, "e": 0.1]), "e")
        XCTAssertEqual(QualityScore.chooseKeeper(base: "a", ids: ["a", "e", "f"], favorites: ["f"], edited: ["e"], scores: [:]), "f")
        XCTAssertNil(QualityScore.combined(QualitySignals()))
    }

    func testNoFaceUsesRemainingSignals() {
        let a = QualitySignals(sharpness: 0.9, exposure: 0.9)
        let b = QualitySignals(sharpness: 0.3, exposure: 0.5)
        XCTAssertGreaterThan(QualityScore.combined(a)!, QualityScore.combined(b)!)
    }

    func testRekeyedKeepsGroupMembers() {
        let g = PhotoGroup(representativeId: "a", keeperId: "a",
                           members: [GroupMember(id: "b", hamming: 2, distance: 0.1)])
        let r = g.rekeyed(favorites: [], scores: ["a": 0.2, "b": 0.8])
        XCTAssertEqual(r.keeperId, "b")
        XCTAssertEqual(r.representativeId, "a")
        XCTAssertEqual(r.allIds, g.allIds)
    }
}
