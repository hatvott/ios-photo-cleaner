import Foundation
import XCTest
@testable import PhotoCleanerCore

/// Đo thời gian và RAM đỉnh của bước gom nhóm trên dữ liệu GIẢ LẬP. Chỉ chạy khi đặt biến môi trường BENCH=1:
/// `BENCH=1 swift test -c release -Xswiftc -enable-testing --filter GroupingBenchmarkTests`
/// Không gồm thời gian đọc ảnh, pHash, feature print. Số trên máy CI không thay số đo trên iPhone.
final class GroupingBenchmarkTests: XCTestCase {

    func testGroupingAtScale() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["BENCH"] == "1", "Đặt BENCH=1 để đo")
        // Cỡ tăng dần vì RAM đỉnh là số cộng dồn của cả tiến trình.
        for n in [1_000, 10_000, 50_000] {
            run(n)
        }
    }

    private func run(_ n: Int) {
        let data = Synthetic(count: n)
        var calls = 0
        let distance: (String, String) -> Float? = { a, b in
            calls += 1
            return data.cluster[a] == data.cluster[b] ? 0.1 : 1.2
        }

        var candidates = DuplicateCandidates(ids: [], rotatedRequests: [])
        let t1 = seconds {
            candidates = DuplicateGrouper.candidates(items: data.items, maxHamming: 15, variantMaxHamming: 12)
        }
        var duplicates: [PhotoGroup] = []
        let t2 = seconds {
            duplicates = DuplicateGrouper.group(
                items: data.items, maxHamming: 15, variantMaxHamming: 12, maxDistance: 0.4,
                distance: { a, b, _ in distance(a, b) }
            )
        }
        let used = Set(duplicates.flatMap { $0.allIds })
        var similar: [PhotoGroup] = []
        let t3 = seconds {
            _ = SimilarGrouper.candidateIds(items: data.items, windowSeconds: 120, excluding: used)
            similar = SimilarGrouper.group(
                items: data.items, windowSeconds: 120, maxDistance: 0.8, excluding: used, distance: distance
            )
        }
        print(String(
            format: "BENCH n=%d loc_trung=%.2fs nhom_trung=%.2fs nhom_giong=%.2fs tong=%.2fs ram_dinh=%.0fMB "
                + "ung_vien=%d xoay=%d nhom_trung=%d nhom_giong=%d goi_khoang_cach=%d",
            n, t1, t2, t3, t1 + t2 + t3, peakMegabytes(),
            candidates.ids.count, candidates.rotatedRequests.count, duplicates.count, similar.count, calls
        ))
        XCTAssertFalse(duplicates.isEmpty)
        XCTAssertFalse(similar.isEmpty)
    }

    private func seconds(_ body: () -> Void) -> Double {
        let start = Date()
        body()
        return Date().timeIntervalSince(start)
    }

    private func peakMegabytes() -> Double {
        #if canImport(Darwin)
        var usage = rusage()
        getrusage(RUSAGE_SELF, &usage)
        return Double(usage.ru_maxrss) / 1_048_576 // macOS tính bằng byte
        #else
        return 0
        #endif
    }
}

/// Thư viện giả lập xác định: khoảng 10% ảnh là bản trùng (một phần xoay), 20% nằm trong loạt chụp liên tiếp,
/// còn lại hash ngẫu nhiên. Có đủ hash xoay và hash vùng giữa nên mỗi cặp tốn đủ 6 phép so.
private struct Synthetic {
    var items: [GroupItem] = []
    var cluster: [String: Int] = [:]

    init(count: Int) {
        var state: UInt64 = 2026
        func random() -> UInt64 {
            state = state &+ 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
        func flipped(_ hash: UInt64) -> UInt64 {
            hash ^ (1 << (random() % 64)) ^ (1 << (random() % 64))
        }
        var time = 0.0
        var group = 0
        while items.count < count {
            let kind = random() % 100
            let size = kind < 15 ? Int(2 + random() % 4) : 1
            let isDuplicate = kind < 5
            let base = random()
            group += 1
            time += 600
            for k in 0..<size where items.count < count {
                let id = "a\(items.count)"
                let hash = k == 0 ? base : (isDuplicate ? flipped(base) : random())
                var rotated = [random(), random(), random()]
                // Một phần bản trùng chỉ khớp nhờ xoay.
                let turned = isDuplicate && k == 1 && random() % 4 == 0
                if turned { rotated[0] = flipped(base) }
                items.append(GroupItem(
                    id: id, hash: turned ? random() : hash,
                    date: Date(timeIntervalSince1970: time + Double(k) * 3),
                    pixelWidth: 4032, pixelHeight: 3024,
                    sharpness: Double(random() % 2000), byteSize: Int64(random() % 5_000_000),
                    rotatedHashes: rotated, cropHash: random()
                ))
                cluster[id] = group
            }
        }
    }
}
