import Foundation
import Photos
import Vision
import CoreGraphics
import PhotoCleanerCore

struct DocumentHit: Identifiable, Sendable, Hashable {
    let id: String
    let category: DocumentCategory
}

/// Quét gợi ý ảnh tài liệu/hóa đơn/ảnh chat bằng Vision trên thumbnail (chạy trên máy, không gửi ảnh ra ngoài).
/// Chỉ gợi ý nhóm, không tự xóa. TODO(Mac/CI): chưa đo độ đúng (mục tiêu ≥85% trên 200 ảnh mẫu) và tốc độ.
final class DocumentScanService: @unchecked Sendable {
    private let library: PhotoLibraryService
    /// Giới hạn số ảnh quét mỗi lần (ảnh mới nhất trước) để không treo máy; chưa đo.
    static let maxPhotos = 1500
    static let concurrency = 2

    init(library: PhotoLibraryService) { self.library = library }

    func scan(progress: @escaping @Sendable (Double) -> Void) async -> [DocumentHit] {
        let opts = PHFetchOptions()
        opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        opts.fetchLimit = Self.maxPhotos
        let fetched = PHAsset.fetchAssets(with: .image, options: opts)
        var items: [(id: String, w: Int, h: Int, shot: Bool)] = []
        fetched.enumerateObjects { a, _, _ in
            items.append((a.localIdentifier, a.pixelWidth, a.pixelHeight, a.mediaSubtypes.contains(.photoScreenshot)))
        }
        let total = max(1, items.count)
        var hits: [DocumentHit] = []
        var done = 0
        await withTaskGroup(of: DocumentHit?.self) { group in
            var it = items.makeIterator()
            func addNext() -> Bool {
                guard let item = it.next() else { return false }
                group.addTask {
                    guard !Task.isCancelled, !item.shot,
                          let image = await self.library.loadThumbnail(localIdentifier: item.id) else { return nil }
                    let s = Self.signals(image, w: item.w, h: item.h, shot: item.shot)
                    guard let cat = DocumentClassifier.classify(s) else { return nil }
                    return DocumentHit(id: item.id, category: cat)
                }
                return true
            }
            for _ in 0..<Self.concurrency { _ = addNext() }
            for await hit in group {
                done += 1
                if let hit { hits.append(hit) }
                progress(Double(done) / Double(total))
                if !Task.isCancelled { _ = addNext() }
            }
        }
        return hits
    }

    static func signals(_ image: CGImage, w: Int, h: Int, shot: Bool) -> DocumentSignals {
        let classify = VNClassifyImageRequest()
        let text = VNRecognizeTextRequest()
        text.recognitionLevel = .fast
        text.usesLanguageCorrection = false
        let handler = VNImageRequestHandler(cgImage: image, options: [:])
        try? handler.perform([classify, text])
        let labels = (classify.results ?? []).filter { $0.confidence >= 0.1 }.map { (name: $0.identifier, confidence: $0.confidence) }
        let chars = (text.results ?? []).compactMap { $0.topCandidates(1).first?.string.count }.reduce(0, +)
        return DocumentSignals(labels: labels, textCharCount: chars, pixelWidth: w, pixelHeight: h, isScreenshot: shot)
    }
}
