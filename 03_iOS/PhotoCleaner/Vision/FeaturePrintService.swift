import Foundation
import Vision
import CoreGraphics
import ImageIO
import Accelerate
import PhotoCleanerCore

/// Dữ liệu feature print đã lưu: bản archive của VNFeaturePrintObservation + thông tin mô tả.
struct FeaturePrintData: Sendable {
    let data: Data
    let revision: Int
    let elementType: Int
    let elementCount: Int
}

enum FeaturePrintError: Error {
    case noResult
}

/// Tính và so feature print (VNGenerateImageFeaturePrintRequest). Tính lười: chỉ cho ảnh nằm trong cặp ứng viên.
///
/// Khoảng cách KHÔNG dùng `computeDistance` của Vision: thang của hàm đó đổi theo revision (Revision1 là vector
/// 2048 chiều không chuẩn hóa, khoảng cách cỡ hàng chục; Revision2 là 768 chiều đã chuẩn hóa, cỡ 0–2), nên ngưỡng
/// 0,4/0,8 trong thresholds.json không lọt cặp nào khi chạy Revision1 (lỗi Trùng 0/Giống 0 trên Simulator 07/12/2026).
/// Ở đây chuẩn hóa vector về độ dài 1 rồi lấy khoảng cách Euclid: thang luôn 0–2 (= sqrt(2 - 2 cos)), mọi revision.
final class FeaturePrintService: @unchecked Sendable {
    /// Revision2 (iOS 17+, 768 chiều) khi có và chạy đúng; Revision1 cho iOS 16 hoặc khi Revision2 hỏng trên máy.
    /// Thử một lần bằng 2 ảnh nhỏ tự vẽ rất khác nhau: phải tính được và cho khoảng cách > 0,01. Trên Simulator
    /// (CI 07/12/2026, iOS 26.2) Revision2 không báo lỗi nhưng trả CÙNG một vector cho mọi ảnh (thiếu tệp mô hình,
    /// log "fopen failed for data file"), nên chỉ bắt lỗi là không đủ.
    /// Hai revision không so được với nhau: feature print lưu DB khác revision hiện tại sẽ được tính lại.
    static let revision: Int = {
        if #available(iOS 17.0, *) {
            let rev2 = VNGenerateImageFeaturePrintRequestRevision2
            if FeaturePrintService.revisionWorks(rev2) { return rev2 }
            #if DEBUG
            NSLog("SMOKE fp revision2_hong -> dung revision1")
            #endif
        }
        return VNGenerateImageFeaturePrintRequestRevision1
    }()

    /// Feature print của revision đang dùng có phân biệt được ảnh không: cùng cảnh lệch sáng 5% phải gần hơn hẳn
    /// (dưới một nửa) so với hai cảnh khác nhau. Trên Simulator CI (07/12/2026) Revision1 cho ảnh nén lại cách ảnh gốc
    /// 0,12, bằng đúng hai ảnh khác hẳn nhau (chấm 351.000 cặp có nhãn), nên phải kiểm trước khi tin khoảng cách.
    /// Sai thì DetectionService chuyển sang chỉ dùng pHash (ngưỡng chặt hơn, không tự tick xóa).
    static let isUsable: Bool = {
        let r = FeaturePrintService.revision
        guard let a = FeaturePrintService.probeImage(variant: 0, brightness: 1), let a2 = FeaturePrintService.probeImage(variant: 0, brightness: 0.95),
              let b = FeaturePrintService.probeImage(variant: 1, brightness: 1),
              let oa = try? FeaturePrintService.makeObservation(from: a, revision: r),
              let oa2 = try? FeaturePrintService.makeObservation(from: a2, revision: r),
              let ob = try? FeaturePrintService.makeObservation(from: b, revision: r),
              let va = FeaturePrintService.unitVector(oa), let va2 = FeaturePrintService.unitVector(oa2), let vb = FeaturePrintService.unitVector(ob),
              let near = FeaturePrintService.unitDistance(va, va2), let far = FeaturePrintService.unitDistance(va, vb) else { return false }
        let ok = far > 0.01 && near < 0.5 * far
        #if DEBUG
        NSLog("SMOKE fp kiem_phan_biet revision=%d near=%.4f far=%.4f dung_duoc=%@", r, near, far, String(ok))
        #endif
        return ok
    }()

    /// Revision tính được và phân biệt được 2 ảnh khác hẳn nhau.
    static func revisionWorks(_ revision: Int) -> Bool {
        guard let a = probeImage(variant: 0), let b = probeImage(variant: 1),
              let oa = try? makeObservation(from: a, revision: revision),
              let ob = try? makeObservation(from: b, revision: revision),
              let va = unitVector(oa), let vb = unitVector(ob),
              let d = unitDistance(va, vb) else { return false }
        return d > 0.01
    }

    /// Ảnh 128x128 để thử revision: 0 = nền xanh, hình tròn vàng (nhân độ sáng k); 1 = sọc đỏ trắng, hình vuông đen.
    private static func probeImage(variant: Int, brightness k: CGFloat = 1) -> CGImage? {
        let side = 128
        guard let ctx = CGContext(
            data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        if variant == 0 {
            ctx.setFillColor(red: 0.2 * k, green: 0.5 * k, blue: 0.8 * k, alpha: 1)
            ctx.fill(CGRect(x: 0, y: 0, width: side, height: side))
            ctx.setFillColor(red: 0.95 * k, green: 0.8 * k, blue: 0.1 * k, alpha: 1)
            ctx.fillEllipse(in: CGRect(x: 32, y: 32, width: 64, height: 64))
        } else {
            for i in 0..<8 {
                ctx.setFillColor(red: i % 2 == 0 ? 0.9 : 1, green: i % 2 == 0 ? 0.1 : 1, blue: i % 2 == 0 ? 0.1 : 1, alpha: 1)
                ctx.fill(CGRect(x: 0, y: i * 16, width: side, height: 16))
            }
            ctx.setFillColor(red: 0, green: 0, blue: 0, alpha: 1)
            ctx.fill(CGRect(x: 40, y: 40, width: 48, height: 48))
        }
        return ctx.makeImage()
    }

    private let library: PhotoLibraryService
    private let store: IndexStore
    private let lock = NSLock()
    /// Khóa "id" cho hướng gốc, "id#k" cho ảnh xoay k lần 90 độ thuận chiều kim đồng hồ (chỉ trong RAM, không lưu DB).
    /// Giá trị là vector đã chuẩn hóa độ dài 1.
    private var cache: [String: [Float]] = [:]

    init(library: PhotoLibraryService, store: IndexStore) {
        self.library = library
        self.store = store
    }

    // MARK: - Chuẩn bị (nạp từ DB hoặc tính mới)

    /// Đảm bảo mọi id đều có feature print trong bộ nhớ (nếu tính được). Id không tính được sẽ không có khoảng cách.
    func prepare(ids: [String], maxConcurrent: Int = 3) async {
        var toCompute: [String] = []
        for id in ids where cachedObservation(id) == nil {
            if let stored = try? store.featurePrint(id: id),
               stored.revision == Self.revision,
               let observation = Self.unarchive(stored.data),
               let vector = Self.unitVector(observation) {
                setCached(id, vector)
            } else {
                toCompute.append(id)
            }
        }
        guard !toCompute.isEmpty else { return }
        ScanMetrics.shared.addFeaturePrintComputed(toCompute.count)
        // Fetch PHAsset 1 lần cho cả danh sách thay vì 1 truy vấn mỗi ảnh.
        let refs = library.fetchAssetRefs(localIdentifiers: toCompute)
        #if DEBUG
        let started0 = Date()
        NSLog("SMOKE fp bat_dau can_tinh=%d", toCompute.count)
        #endif

        let limit = max(1, maxConcurrent)
        // Ghi DB theo lô: bị hủy hoặc app bị tắt giữa chừng thì phần đã tính không mất (trước đây chỉ ghi ở cuối).
        let saveBatchSize = 200
        let computedCount: Int = await withTaskGroup(of: (String, FeaturePrintData)?.self) { group -> Int in
            var iterator = toCompute.makeIterator()
            var started = 0
            while started < limit, let id = iterator.next() {
                group.addTask { await self.compute(id: id, asset: refs[id]) }
                started += 1
            }
            var done = 0
            var pending: [(String, FeaturePrintData)] = []
            while let item = await group.next() {
                if let item {
                    done += 1
                    pending.append(item)
                    if pending.count >= saveBatchSize {
                        // Lỗi ghi cache không làm hỏng kết quả: feature print vẫn nằm trong bộ nhớ.
                        try? self.store.saveFeaturePrints(pending)
                        pending.removeAll(keepingCapacity: true)
                    }
                }
                #if DEBUG
                if item != nil, done % 100 == 0 {
                    NSLog("SMOKE fp da_tinh=%d/%d sau %.0fs", done, toCompute.count, Date().timeIntervalSince(started0))
                }
                #endif
                if !Task.isCancelled, let id = iterator.next() {
                    group.addTask { await self.compute(id: id, asset: refs[id]) }
                }
            }
            if !pending.isEmpty { try? self.store.saveFeaturePrints(pending) }
            return done
        }
        #if DEBUG
        NSLog("SMOKE fp xong tinh_duoc=%d/%d sau %.0fs", computedCount, toCompute.count, Date().timeIntervalSince(started0))
        #endif
    }

    /// Tính feature print cho ảnh xoay (chỉ các cặp khớp nhờ xoay, thường rất ít). Không ghi DB.
    /// Hướng xoay do Vision thực hiện qua `orientation`, không phải ta vẽ lại ảnh.
    func prepareRotated(_ refs: Set<RotatedRef>) async {
        for ref in refs where ref.quarterTurns > 0 && ref.quarterTurns < 4 {
            if Task.isCancelled { return }
            let key = Self.key(ref.id, ref.quarterTurns)
            if cachedObservation(key) != nil { continue }
            guard let image = await library.loadThumbnail(localIdentifier: ref.id) else { continue }
            let observation = autoreleasepool { () -> VNFeaturePrintObservation? in
                try? Self.makeObservation(from: image, orientation: Self.orientation(forQuarterTurns: ref.quarterTurns))
            }
            if let observation, let vector = Self.unitVector(observation) { setCached(key, vector) }
        }
    }

    static func key(_ id: String, _ quarterTurns: Int) -> String {
        quarterTurns == 0 ? id : "\(id)#\(quarterTurns)"
    }

    /// Ảnh xoay k lần 90 độ thuận chiều kim đồng hồ ~ EXIF orientation: 1 -> .right, 2 -> .down, 3 -> .left
    /// (".right" = 0th row ở bên phải, cần xoay 90 độ thuận chiều kim đồng hồ để hiển thị đúng).
    /// TODO(Mac): kiểm hướng bằng 1 ảnh có chữ: feature print của ảnh A xoay thật 90 CW phải gần A khi dùng .left cho ảnh đó.
    static func orientation(forQuarterTurns k: Int) -> CGImagePropertyOrientation {
        switch ((k % 4) + 4) % 4 {
        case 1: return .right
        case 2: return .down
        case 3: return .left
        default: return .up
        }
    }

    private func compute(id: String, asset: AssetRef? = nil) async -> (String, FeaturePrintData)? {
        guard let image = await library.loadThumbnail(localIdentifier: id, asset: asset) else {
            #if DEBUG
            NSLog("SMOKE fp khong_tai_thumbnail")
            #endif
            return nil
        }
        return autoreleasepool { () -> (String, FeaturePrintData)? in
            let observation: VNFeaturePrintObservation
            do {
                observation = try Self.makeObservation(from: image)
            } catch {
                #if DEBUG
                NSLog("SMOKE fp loi_vision: %@", String(describing: error))
                #endif
                return nil
            }
            // Cache trước khi archive: archive lỗi thì ảnh vẫn tham gia nhóm trong lần quét này.
            guard let vector = Self.unitVector(observation) else {
                #if DEBUG
                NSLog("SMOKE fp vector_rong type=%d count=%d", Int(observation.elementType.rawValue), observation.elementCount)
                #endif
                return nil
            }
            setCached(id, vector)
            // TODO(Mac): kiểm archive VNFeaturePrintObservation bằng NSSecureCoding chạy được.
            let archived: Data
            do {
                archived = try Self.archive(observation)
            } catch {
                #if DEBUG
                NSLog("SMOKE fp loi_archive: %@", String(describing: error))
                #endif
                return nil
            }
            return (id, FeaturePrintData(
                data: archived,
                revision: Self.revision,
                elementType: Int(observation.elementType.rawValue),
                elementCount: observation.elementCount
            ))
        }
    }

    // MARK: - Khoảng cách

    /// Khoảng cách Euclid giữa hai vector đã chuẩn hóa (thang 0–2), với ảnh B xoay `quarterTurnsOfB` lần 90 độ.
    /// Nil nếu thiếu feature print hoặc hai vector khác số chiều (khác revision).
    func distance(_ a: String, _ b: String, quarterTurnsOfB: Int = 0) -> Float? {
        guard let va = cachedObservation(a), let vb = cachedObservation(Self.key(b, quarterTurnsOfB)) else {
            return nil
        }
        return Self.unitDistance(va, vb)
    }

    /// Khoảng cách Euclid giữa hai vector đơn vị. Nil nếu khác số chiều hoặc rỗng.
    static func unitDistance(_ a: [Float], _ b: [Float]) -> Float? {
        guard !a.isEmpty, a.count == b.count else { return nil }
        var sq: Float = 0
        vDSP_distancesq(a, 1, b, 1, &sq, vDSP_Length(a.count))
        return sq.squareRoot()
    }

    /// Đọc dữ liệu thô của feature print (Float hoặc Double) và chuẩn hóa về độ dài 1. Nil nếu không đọc được.
    static func unitVector(_ observation: VNFeaturePrintObservation) -> [Float]? {
        let count = observation.elementCount
        let data = observation.data
        guard count > 0 else { return nil }
        var v = [Float](repeating: 0, count: count)
        switch observation.elementType {
        case .float:
            guard data.count >= count * MemoryLayout<Float>.size else { return nil }
            v.withUnsafeMutableBytes { dst in _ = data.copyBytes(to: dst, count: count * MemoryLayout<Float>.size) }
        case .double:
            guard data.count >= count * MemoryLayout<Double>.size else { return nil }
            var d = [Double](repeating: 0, count: count)
            d.withUnsafeMutableBytes { dst in _ = data.copyBytes(to: dst, count: count * MemoryLayout<Double>.size) }
            for i in 0..<count { v[i] = Float(d[i]) }
        default:
            return nil
        }
        return normalized(v)
    }

    /// Chia vector cho độ dài của nó. Nil nếu độ dài bằng 0 hoặc không hữu hạn.
    static func normalized(_ v: [Float]) -> [Float]? {
        var sumSq: Float = 0
        vDSP_svesq(v, 1, &sumSq, vDSP_Length(v.count))
        let norm = sumSq.squareRoot()
        guard norm.isFinite, norm > 0 else { return nil }
        var out = [Float](repeating: 0, count: v.count)
        var divisor = norm
        vDSP_vsdiv(v, 1, &divisor, &out, 1, vDSP_Length(v.count))
        return out
    }

    // MARK: - Nội bộ

    private func cachedObservation(_ id: String) -> [Float]? {
        lock.lock()
        defer { lock.unlock() }
        return cache[id]
    }

    private func setCached(_ id: String, _ vector: [Float]) {
        lock.lock()
        cache[id] = vector
        lock.unlock()
    }

    #if DEBUG
    /// Bản sao vector hướng gốc đang trong bộ nhớ (chỉ để ghi cặp khi chạy thử CI, xem SmokePairDump).
    func debugVectors() -> [String: [Float]] {
        lock.lock()
        defer { lock.unlock() }
        return cache.filter { !$0.key.contains("#") }
    }
    #endif

    /// Giải phóng bộ nhớ sau khi dựng nhóm xong.
    func clearMemoryCache() {
        lock.lock()
        cache.removeAll()
        lock.unlock()
    }

    static func makeObservation(
        from image: CGImage, orientation: CGImagePropertyOrientation = .up, revision: Int? = nil
    ) throws -> VNFeaturePrintObservation {
        let request = VNGenerateImageFeaturePrintRequest()
        request.revision = revision ?? Self.revision
        // TODO(Mac): kiểm imageCropAndScaleOption mặc định (centerCrop) có làm lệch ảnh dọc/ngang; thử .scaleFill.
        // TODO(Mac): trên Simulator Vision có thể chạy CPU; kiểm kết quả giống thiết bị thật.
        let handler = VNImageRequestHandler(cgImage: image, orientation: orientation, options: [:])
        try handler.perform([request])
        guard let observation = request.results?.first as? VNFeaturePrintObservation else {
            throw FeaturePrintError.noResult
        }
        // TODO(Mac): ghi lại elementType/elementCount thực tế (giả định ~768 chiều Float32) vào ghi chú M0.
        return observation
    }

    /// TODO(Mac): kiểm VNFeaturePrintObservation archive/unarchive được qua NSSecureCoding.
    static func archive(_ observation: VNFeaturePrintObservation) throws -> Data {
        try NSKeyedArchiver.archivedData(withRootObject: observation, requiringSecureCoding: true)
    }

    static func unarchive(_ data: Data) -> VNFeaturePrintObservation? {
        try? NSKeyedUnarchiver.unarchivedObject(ofClass: VNFeaturePrintObservation.self, from: data)
    }
}
