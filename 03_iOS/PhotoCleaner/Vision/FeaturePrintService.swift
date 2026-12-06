import Foundation
import Vision
import CoreGraphics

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
                if let id = iterator.next() {
                    group.addTask { await self.compute(id: id) }
                }
            }
            return out
        }
        if !computed.isEmpty {
            // Lỗi ghi cache không làm hỏng kết quả: feature print vẫn nằm trong bộ nhớ.
            try? store.saveFeaturePrints(computed)
        }
    }

    private func compute(id: String) async -> (String, FeaturePrintData)? {
        guard let image = await library.loadThumbnail(localIdentifier: id) else { return nil }
        return autoreleasepool { () -> (String, FeaturePrintData)? in
            guard let observation = try? Self.makeObservation(from: image) else { return nil }
            // Cache trước khi archive: archive lỗi thì ảnh vẫn tham gia nhóm trong lần quét này.
            setCached(id, observation)
            // TODO(Mac): kiểm archive VNFeaturePrintObservation bằng NSSecureCoding chạy được.
            guard let archived = try? Self.archive(observation) else { return nil }
            return (id, FeaturePrintData(
                data: archived,
                revision: Self.revision,
                elementType: Int(observation.elementType.rawValue),
                elementCount: observation.elementCount
            ))
        }
    }

    // MARK: - Khoảng cách

    /// Khoảng cách giữa hai ảnh qua computeDistance. Nil nếu thiếu feature print hoặc lỗi.
    func distance(_ a: String, _ b: String) -> Float? {
        guard let oa = cachedObservation(a), let ob = cachedObservation(b) else { return nil }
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

    static func makeObservation(from image: CGImage) throws -> VNFeaturePrintObservation {
        let request = VNGenerateImageFeaturePrintRequest()
        request.revision = revision
        // TODO(Mac): kiểm imageCropAndScaleOption mặc định (centerCrop) có làm lệch ảnh dọc/ngang; thử .scaleFill.
        // TODO(Mac): trên Simulator Vision có thể chạy CPU; kiểm kết quả giống thiết bị thật.
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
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
