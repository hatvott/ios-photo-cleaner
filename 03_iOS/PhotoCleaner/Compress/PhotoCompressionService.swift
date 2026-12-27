import Foundation
import Photos
import ImageIO
import UniformTypeIdentifiers
import PhotoCleanerCore

/// Ảnh ứng viên nén (US-4): từ 8 MB, có trên máy.
struct PhotoCandidate: Identifiable, Sendable, Equatable {
    let id: String
    let bytes: Int64
}

/// Nén ảnh lớn sang HEIC chất lượng 0,8 bằng ImageIO, giữ EXIF/GPS; chỉ tạo bản mới, không xóa gốc.
/// TODO(Mac/CI): chưa build, chưa đo tỷ lệ nén thật (mục tiêu ≥40%).
final class PhotoCompressionService: @unchecked Sendable {
    static let quality = 0.8

    /// Duyệt tối đa `scanLimit` ảnh nhiều điểm ảnh nhất, giữ ảnh ≥8 MB đang có trên máy (không tải iCloud).
    func loadCandidates(limit: Int = 40, scanLimit: Int = 150) async -> [PhotoCandidate] {
        let opts = PHFetchOptions()
        opts.fetchLimit = 0
        let fetched = PHAsset.fetchAssets(with: .image, options: opts)
        var assets: [PHAsset] = []
        fetched.enumerateObjects { a, _, _ in assets.append(a) }
        let top = assets.sorted { $0.pixelWidth * $0.pixelHeight > $1.pixelWidth * $1.pixelHeight }.prefix(scanLimit)
        var out: [PhotoCandidate] = []
        for a in top {
            if Task.isCancelled { break }
            guard let data = await imageData(a) else { continue }
            let c = CompressionCandidate(id: a.localIdentifier, kind: .photo, byteSize: Int64(data.count), isLocal: true)
            if CompressionPlanner.isEligible(c) { out.append(PhotoCandidate(id: a.localIdentifier, bytes: Int64(data.count))) }
        }
        return out.sorted { $0.bytes > $1.bytes }.prefix(limit).map { $0 }
    }

    func compress(_ photo: PhotoCandidate) async throws -> CompressionResult {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [photo.id], options: nil).firstObject,
              let data = await imageData(asset) else { throw CompressionError.notLocal }
        guard let heic = Self.encodeHEIC(data), CompressionPlanner.isValidPhotoOutput(originalBytes: Int64(data.count), newBytes: Int64(heic.count)) else {
            throw CompressionError.invalidOutput
        }
        var placeholderId: String?
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let req = PHAssetCreationRequest.forAsset()
                let o = PHAssetResourceCreationOptions()
                o.uniformTypeIdentifier = UTType.heic.identifier
                req.addResource(with: .photo, data: heic, options: o)
                req.creationDate = asset.creationDate
                req.location = asset.location
                placeholderId = req.placeholderForCreatedAsset?.localIdentifier
            }
        } catch { throw CompressionError.saveFailed }
        guard let id = placeholderId else { throw CompressionError.saveFailed }
        return CompressionResult(originalId: photo.id, newId: id, originalBytes: Int64(data.count), newBytes: Int64(heic.count))
    }

    /// Mã hóa lại sang HEIC 0,8, sao chép metadata từ nguồn.
    static func encodeHEIC(_ data: Data) -> Data? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(out, UTType.heic.identifier as CFString, 1, nil) else { return nil }
        let props: [CFString: Any] = [kCGImageDestinationLossyCompressionQuality: quality]
        CGImageDestinationAddImageFromSource(dest, src, 0, props as CFDictionary)
        return CGImageDestinationFinalize(dest) ? out as Data : nil
    }

    private func imageData(_ asset: PHAsset) async -> Data? {
        let o = PHImageRequestOptions()
        o.isNetworkAccessAllowed = false
        o.version = .original
        o.deliveryMode = .highQualityFormat
        return await withCheckedContinuation { (c: CheckedContinuation<Data?, Never>) in
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: o) { data, _, _, _ in
                c.resume(returning: data)
            }
        }
    }
}
