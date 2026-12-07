#if DEBUG
import Foundation
import Photos
import PhotoCleanerCore

/// Chỉ bản DEBUG, chỉ khi chạy thử CI (`-smokeAutoScan`): ghi khoảng cách feature print của MỌI cặp ảnh đã có
/// feature print, kèm tên file gốc, ra Application Support/PhotoCleaner/smoke_pairs.csv. ci/smoke_sim.sh chép file
/// ra artifact để chấm theo manifest của bộ ảnh tổng hợp và chọn ngưỡng theo revision (04_Do_luong).
/// Không chạy trên bản phát hành; tên file là của bộ ảnh tổng hợp, không phải ảnh người dùng.
/// Trên iPhone cài bằng IPA (không truyền được cờ dòng lệnh) bật bằng công tắc "Đo đạc" trong Cài đặt bản DEBUG.
enum SmokePairDump {
    static let defaultsKey = "debug.recordPairs"
    /// Quá số ảnh này thì không ghi mọi cặp (n² dòng): 3.000 ảnh ~4,5 triệu cặp, ~150 MB.
    static let maxImages = 3_000

    static var isEnabled: Bool {
        ProcessInfo.processInfo.arguments.contains("-smokeAutoScan") || UserDefaults.standard.bool(forKey: defaultsKey)
    }

    /// Thư mục ghi smoke_pairs.csv, smoke_groups.txt.
    static var outputDirectory: URL? {
        try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ).appendingPathComponent("PhotoCleaner", isDirectory: true)
    }

    /// Các tệp đo đã ghi (để chia sẻ ra ngoài từ màn Cài đặt).
    static var existingFiles: [URL] {
        guard let dir = outputDirectory else { return [] }
        return ["smoke_pairs.csv", "smoke_groups.txt"]
            .map { dir.appendingPathComponent($0) }
            .filter { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func write(vectors: [String: [Float]], revision: Int) {
        guard isEnabled, vectors.count > 1 else { return }
        guard vectors.count <= maxImages else {
            NSLog("SMOKE nhom ghi_cap_bo_qua anh=%d > %d", vectors.count, maxImages)
            return
        }
        let started = Date()
        let ids = vectors.keys.sorted()
        let names = filenames(for: ids)
        var out = "# revision=\(revision) dims=\(vectors.values.first?.count ?? 0) anh=\(ids.count)\n"
        out += "a,b,distance\n"
        out.reserveCapacity(min(ids.count * ids.count * 10, 64_000_000)) // chặn tràn/cấp phát khổng lồ khi nhiều ảnh
        let vs = ids.map { vectors[$0]! }
        let labels = ids.map { names[$0] ?? $0 }
        for i in 0..<(ids.count - 1) {
            for j in (i + 1)..<ids.count {
                guard let d = FeaturePrintService.unitDistance(vs[i], vs[j]) else { continue }
                out += labels[i] + "," + labels[j] + "," + String(format: "%.5f", d) + "\n"
            }
        }
        do {
            let dir = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
            ).appendingPathComponent("PhotoCleaner", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try out.write(to: dir.appendingPathComponent("smoke_pairs.csv"), atomically: true, encoding: .utf8)
            NSLog("SMOKE nhom ghi_cap anh=%d sau %.0fs", ids.count, Date().timeIntervalSince(started))
        } catch {
            NSLog("SMOKE nhom ghi_cap_loi %@", String(describing: error))
        }
    }

    /// Ghi mỗi nhóm trùng/giống thành 1 dòng log "SMOKE grp ..." (tên file gốc, Hamming, khoảng cách) để chấm
    /// nhóm nào gộp nhầm theo manifest. Chỉ chạy khi `-smokeAutoScan`.
    static func logGroups(duplicate: [PhotoGroup], similar: [PhotoGroup]) {
        guard isEnabled else { return }
        let allIds = Set((duplicate + similar).flatMap { $0.allIds })
        guard !allIds.isEmpty else { return }
        let names = filenames(for: Array(allIds))
        func label(_ id: String) -> String { names[id] ?? id }
        var lines: [String] = []
        func emit(_ kind: String, _ groups: [PhotoGroup]) {
            for (index, g) in groups.enumerated() {
                let rest = g.members.map { m -> String in
                    "\(label(m.id))(h=\(m.hamming),d=\(String(format: "%.3f", m.distance)),\(m.matchKind))"
                }.joined(separator: " ")
                let text = "\(kind) \(index) rep=\(label(g.representativeId)) giu=\(label(g.keeperId)) | \(rest)"
                NSLog("SMOKE grp %@", text)
                lines.append(text)
            }
        }
        emit("trung", duplicate)
        emit("giong", similar)
        // Log hệ thống có thể cắt dòng dài và ci/smoke_sim.sh chỉ lấy 40 dòng log cuối: ghi thêm đủ danh sách ra file.
        do {
            let dir = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
            ).appendingPathComponent("PhotoCleaner", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try (lines.joined(separator: "\n") + "\n").write(
                to: dir.appendingPathComponent("smoke_groups.txt"), atomically: true, encoding: .utf8)
        } catch {
            NSLog("SMOKE nhom ghi_nhom_loi %@", String(describing: error))
        }
    }

    /// Tên file gốc (PHAssetResource.originalFilename) theo localIdentifier.
    private static func filenames(for ids: [String]) -> [String: String] {
        var map: [String: String] = [:]
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil)
        assets.enumerateObjects { asset, _, _ in
            if let name = PHAssetResource.assetResources(for: asset).first?.originalFilename {
                map[asset.localIdentifier] = name
            }
        }
        return map
    }
}
#endif
