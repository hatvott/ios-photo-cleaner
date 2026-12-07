import Foundation
import Vision
import CoreGraphics
import ImageIO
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
/// Thang khoảng cách không có trong tài liệu Apple và có thể đổi theo revision/iOS: ghim revision, đo lại ở M1.
final class FeaturePrintService: @unchecked Sendable {
    /// Ghim revision tường minh. Revision1 có từ iOS 13, nên dùng được mọi máy iOS 16+ và cho kết quả nhất quán.
    /// TODO(Mac): thử VNGenerateImageFeaturePrintRequestRevision2 (iOS 17+) bằng #available, so P/R rồi quyết định.
    static let revision: Int = VNGenerateImageFeaturePrintRequestRevision1

    private let library: PhotoLibraryService
    private let store: IndexStore
    private let lock = NSLock()
    /// Khóa "id" cho hướng gốc, "id#k" cho ảnh xoay k lần 90 độ thuận chiều kim đồng hồ (chỉ trong RAM, không lưu DB).
    private var cache: [String: VNFeaturePrintObservation] = [:]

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
               let observation = Self.unarchive(stored.data) {
                setCached(id, observation)
            } else {
                toCompute.append(id)
            }
        }
        guard !toCompute.isEmpty else { return }
        #if DEBUG
        let started0 = Date()
        NSLog("SMOKE fp bat_dau can_tinh=%d", toCompute.count)
        #endif

        let limit = max(1, maxConcurrent)
        let computed: [(String, FeaturePrintData)] = await withTaskGroup(of: (String, FeaturePrintData)?.self) { group -> [(String, FeaturePrintData)] in
            var iterator = toCompute.makeIterator()
            var started = 0
            while started < limit, let id = iterator.next() {
                group.addTask { await self.compute(id: id) }
                started += 1
            }
            var out: [(String, FeaturePrintData)] = []
            while let item = await group.next() {
                if let item { out.append(item) }
                #if DEBUG
                if out.count % 100 == 0, item != nil {
                    NSLog("SMOKE fp da_tinh=%d/%d sau %.0fs", out.count, toCompute.count, Date().timeIntervalSince(started0))
                }
                #endif
                if let id = iterator.next() {
                    group.addTask { await self.compute(id: id) }
                }
            }
            return out
        }
        #if DEBUG
        NSLog("SMOKE fp xong tinh_duoc=%d/%d sau %.0fs", computed.count, toCompute.count, Date().timeIntervalSince(started0))
        #endif
        if !computed.isEmpty {
            // Lỗi ghi cache không làm hỏng kết quả: feature print vẫn nằm trong bộ nhớ.
            try? store.saveFeaturePrints(computed)
        }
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
            if let observation { setCached(key, observation) }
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

    private func compute(id: String) async -> (String, FeaturePrintData)? {
        guard let image = await library.loadThumbnail(localIdentifier: id) else {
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
            setCached(id, observation)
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

    /// Khoảng cách giữa hai ảnh qua computeDistance, với ảnh B xoay `quarterTurnsOfB` lần 90 độ.
    /// Nil nếu thiếu feature print hoặc lỗi.
    func distance(_ a: String, _ b: String, quarterTurnsOfB: Int = 0) -> Float? {
        guard let oa = cachedObservation(a), let ob = cachedObservation(Self.key(b, quarterTurnsOfB)) else {
            return nil
        }
        var d: Float = 0
        do {
            try oa.computeDistance(&d, to: ob)
        } catch {
            return nil
        }
        return d
    }

    // MARK: - Nội bộ

    private func cachedObservation(_ id: String) -> VNFeaturePrintObservation? {
        lock.lock()
        defer { lock.unlock() }
        return cache[id]
    }

    private func setCached(_ id: String, _ observation: VNFeaturePrintObservation) {
        lock.lock()
        cache[id] = observation
        lock.unlock()
    }

    /// Giải phóng bộ nhớ sau khi dựng nhóm xong.
    func clearMemoryCache() {
        lock.lock()
        cache.removeAll()
        lock.unlock()
    }

    static func makeObservation(
        from image: CGImage, orientation: CGImagePropertyOrientation = .up
    ) throws -> VNFeaturePrintObservation {
        let request = VNGenerateImageFeaturePrintRequest()
        request.revision = revision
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
