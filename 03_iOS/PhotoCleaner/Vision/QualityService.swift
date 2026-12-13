import Foundation
import Vision
import CoreGraphics
import PhotoCleanerCore

/// Chấm điểm chất lượng ảnh trong nhóm trùng/giống bằng Vision trên thumbnail (chạy trên máy, không gửi ảnh ra ngoài).
/// Tín hiệu: chất lượng khuôn mặt (VNDetectFaceCaptureQualityRequest), mức mở mắt (landmark mắt), độ nét (điểm Laplacian
/// đã có trong chỉ mục). Phơi sáng và thẩm mỹ chưa đo (nil) nên không ảnh hưởng điểm. Chưa đo trên ảnh thật: cần kiểm trên iPhone.
final class QualityService: @unchecked Sendable {
    private let library: PhotoLibraryService
    private let store: IndexStore?
    /// Giới hạn số ảnh chấm MỚI mỗi lần phát hiện (ảnh đã có trong cache không tính) để không kéo dài bước nhóm.
    static let maxPhotosPerRun = 600
    /// Tăng khi đổi cách chấm mặt/mắt để bỏ cache cũ.
    static let cacheVersion = 1
    static let concurrency = 2

    init(library: PhotoLibraryService, store: IndexStore? = nil) {
        self.library = library
        self.store = store
    }

    /// Tín hiệu cho từng ảnh (chỉ ảnh có tín hiệu). `sharpness` lấy từ chỉ mục (thang Laplacian, chuẩn hóa ở đây).
    /// Mặt/mắt lấy từ cache SQLite nếu có; ảnh chưa chấm thì chấm song song rồi lưu lại.
    func signals(ids: [String], sharpness: [String: Double], blurLimit: Double) async -> [String: QualitySignals] {
        let cached = (try? store?.cachedQuality(ids: ids, version: Self.cacheVersion)) ?? [:]
        let todo = Array(ids.filter { cached[$0] == nil }.prefix(Self.maxPhotosPerRun))
        var faces: [String: (face: Double?, eyes: Double?)] = cached
        if !todo.isEmpty {
            var fresh: [(id: String, face: Double?, eyes: Double?)] = []
            await withTaskGroup(of: (String, Double?, Double?, Bool).self) { group in
                var it = todo.makeIterator()
                func addNext() -> Bool {
                    guard let id = it.next() else { return false }
                    group.addTask {
                        guard !Task.isCancelled, let image = await self.library.loadThumbnail(localIdentifier: id) else {
                            return (id, nil, nil, false)
                        }
                        let f = Self.faceSignals(image)
                        return (id, f.face, f.eyes, true)
                    }
                    return true
                }
                for _ in 0..<Self.concurrency { if !addNext() { break } }
                while let r = await group.next() {
                    // Chỉ lưu ảnh thật sự đã chấm (tải được thumbnail), để lần sau chấm lại phần còn thiếu.
                    if r.3 { fresh.append((r.0, r.1, r.2)); faces[r.0] = (r.1, r.2) }
                    if !Task.isCancelled { _ = addNext() }
                }
            }
            try? store?.saveQuality(fresh, version: Self.cacheVersion)
        }
        var out: [String: QualitySignals] = [:]
        for id in ids {
            var s = QualitySignals()
            if let sh = sharpness[id], blurLimit > 0 { s.sharpness = min(1, sh / (blurLimit * 4)) }
            if let f = faces[id] { s.face = f.face; s.eyesOpen = f.eyes }
            if QualityScore.combined(s) != nil { out[id] = s }
        }
        return out
    }

    /// Mặt kém nhất trong ảnh; nil nếu không có mặt hoặc Vision lỗi.
    static func faceSignals(_ image: CGImage) -> (face: Double?, eyes: Double?) {
        let quality = VNDetectFaceCaptureQualityRequest()
        let landmarks = VNDetectFaceLandmarksRequest()
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        do { try handler.perform([quality, landmarks]) } catch { return (nil, nil) }
        let faces = (quality.results ?? []).compactMap { $0.faceCaptureQuality }.map { Double($0) }
        let eyes = (landmarks.results ?? []).compactMap { face -> Double? in
            guard let l = face.landmarks, let le = l.leftEye, let re = l.rightEye else { return nil }
            return min(openness(le), openness(re))
        }
        return (faces.min(), eyes.min())
    }

    /// Tỉ lệ cao/rộng của đường viền mắt: ~0,3 trở lên coi như mở hết, ~0,1 trở xuống coi như nhắm. Ngưỡng là giả định.
    private static func openness(_ region: VNFaceLandmarkRegion2D) -> Double {
        let p = region.normalizedPoints
        guard p.count >= 4 else { return 0.5 }
        let xs = p.map { Double($0.x) }, ys = p.map { Double($0.y) }
        let w = (xs.max() ?? 0) - (xs.min() ?? 0), h = (ys.max() ?? 0) - (ys.min() ?? 0)
        guard w > 0 else { return 0.5 }
        return min(1, max(0, (h / w - 0.1) / 0.2))
    }
}
