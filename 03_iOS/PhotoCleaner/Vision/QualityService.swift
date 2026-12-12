import Foundation
import Vision
import CoreGraphics
import PhotoCleanerCore

/// Chấm điểm chất lượng ảnh trong nhóm trùng/giống bằng Vision trên thumbnail (chạy trên máy, không gửi ảnh ra ngoài).
/// Tín hiệu: chất lượng khuôn mặt (VNDetectFaceCaptureQualityRequest), mức mở mắt (landmark mắt), độ nét (điểm Laplacian
/// đã có trong chỉ mục). Phơi sáng và thẩm mỹ chưa đo (nil) nên không ảnh hưởng điểm. Chưa đo trên ảnh thật: cần kiểm trên iPhone.
final class QualityService: @unchecked Sendable {
    private let library: PhotoLibraryService
    /// Giới hạn số ảnh chấm mỗi lần phát hiện để không kéo dài bước nhóm.
    static let maxPhotosPerRun = 600

    init(library: PhotoLibraryService) { self.library = library }

    /// Tín hiệu cho từng ảnh (chỉ ảnh có tín hiệu). `sharpness` lấy từ chỉ mục (thang Laplacian, chuẩn hóa ở đây).
    func signals(ids: [String], sharpness: [String: Double], blurLimit: Double) async -> [String: QualitySignals] {
        var out: [String: QualitySignals] = [:]
        for id in ids.prefix(Self.maxPhotosPerRun) {
            if Task.isCancelled { break }
            var s = QualitySignals()
            if let sh = sharpness[id], blurLimit > 0 { s.sharpness = min(1, sh / (blurLimit * 4)) }
            if let image = await library.loadThumbnail(localIdentifier: id) {
                let f = Self.faceSignals(image)
                s.face = f.face
                s.eyesOpen = f.eyes
            }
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
