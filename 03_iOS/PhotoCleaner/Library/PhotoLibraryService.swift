import Foundation
import Photos
import CoreGraphics
import UIKit

/// Metadata nhẹ của một ảnh (không giữ PHAsset để truyền qua actor an toàn).
struct AssetMeta: Sendable, Hashable {
    let localIdentifier: String
    let creationDate: Date?
    let modificationDate: Date?
    let pixelWidth: Int
    let pixelHeight: Int
    let isScreenshot: Bool
    let burstId: String?
}

/// Ảnh xám 8 bit, hàng liền nhau (bytesPerRow = width).
struct GrayImage: Sendable {
    let pixels: [UInt8]
    let width: Int
    let height: Int
}

enum LibraryAuthState: Sendable, Equatable {
    case notDetermined, denied, restricted, limited, authorized
}

/// Khóa để continuation chỉ được resume đúng 1 lần dù callback gọi nhiều lần.
private final class ResumeOnce: @unchecked Sendable {
    private let lock = NSLock()
    private var used = false
    func claim() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if used { return false }
        used = true
        return true
    }
}

/// Truy cập PhotoKit: quyền, liệt kê metadata, thumbnail, xóa.
/// Không nạp ảnh gốc, không dùng mạng (isNetworkAccessAllowed = false).
final class PhotoLibraryService: @unchecked Sendable {
    private let cachingManager = PHCachingImageManager()
    private let thumbnailSize: CGSize
    /// Tạo 1 lần, không sửa sau đó. startCaching và requestImage phải dùng cùng targetSize/contentMode/options.
    private let thumbnailOptions: PHImageRequestOptions

    init(thumbnailLongSide: CGFloat = 512) {
        thumbnailSize = CGSize(width: thumbnailLongSide, height: thumbnailLongSide)
        thumbnailOptions = Self.makeOptions()
    }

    private static func makeOptions() -> PHImageRequestOptions {
        let o = PHImageRequestOptions()
        // Không dùng .opportunistic: nó trả bản chất lượng thấp trước, làm lệch điểm nét.
        o.deliveryMode = .highQualityFormat
        o.resizeMode = .fast
        o.isNetworkAccessAllowed = false
        o.isSynchronous = false
        return o
    }

    // MARK: - Quyền

    static func currentAuthState() -> LibraryAuthState {
        map(PHPhotoLibrary.authorizationStatus(for: .readWrite))
    }

    static func requestAuthorization() async -> LibraryAuthState {
        map(await PHPhotoLibrary.requestAuthorization(for: .readWrite))
    }

    private static func map(_ status: PHAuthorizationStatus) -> LibraryAuthState {
        switch status {
        case .notDetermined: return .notDetermined
        case .restricted: return .restricted
        case .denied: return .denied
        case .authorized: return .authorized
        case .limited: return .limited
        @unknown default: return .denied
        }
    }

    // MARK: - Liệt kê metadata (theo lô, chỉ metadata, không đọc ảnh)

    private static let metaBatchSize = 2000

    func fetchAllImageMetas() -> [AssetMeta] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        let result = PHAsset.fetchAssets(with: .image, options: options)
        var metas: [AssetMeta] = []
        metas.reserveCapacity(result.count)
        var start = 0
        while start < result.count {
            let end = min(result.count, start + Self.metaBatchSize)
            autoreleasepool {
                let assets = result.objects(at: IndexSet(integersIn: start..<end))
                for asset in assets { metas.append(Self.meta(from: asset)) }
            }
            start = end
        }
        return metas
    }

    /// Metadata theo danh sách id (dùng cho quét tăng dần). Bỏ qua id không còn hoặc không phải ảnh.
    func fetchMetas(localIdentifiers: [String]) -> [AssetMeta] {
        guard !localIdentifiers.isEmpty else { return [] }
        var metas: [AssetMeta] = []
        var start = 0
        while start < localIdentifiers.count {
            let end = min(localIdentifiers.count, start + Self.metaBatchSize)
            let chunk = Array(localIdentifiers[start..<end])
            let result = PHAsset.fetchAssets(withLocalIdentifiers: chunk, options: nil)
            result.enumerateObjects { asset, _, _ in
                if asset.mediaType == .image { metas.append(Self.meta(from: asset)) }
            }
            start = end
        }
        return metas
    }

    private static func meta(from asset: PHAsset) -> AssetMeta {
        AssetMeta(
            localIdentifier: asset.localIdentifier,
            creationDate: asset.creationDate,
            modificationDate: asset.modificationDate,
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight,
            isScreenshot: asset.mediaSubtypes.contains(.photoScreenshot),
            // TODO(Mac): kiểm burstIdentifier có đủ dùng để gom burst không.
            burstId: asset.burstIdentifier
        )
    }

    // MARK: - Thumbnail

    /// Nạp trước lô kế tiếp bằng đúng tham số sẽ dùng khi requestImage.
    func startCaching(ids: [String]) {
        let assets = Self.assets(for: ids)
        guard !assets.isEmpty else { return }
        cachingManager.startCachingImages(
            for: assets, targetSize: thumbnailSize, contentMode: .aspectFit, options: thumbnailOptions
        )
    }

    func stopCaching(ids: [String]) {
        let assets = Self.assets(for: ids)
        guard !assets.isEmpty else { return }
        cachingManager.stopCachingImages(
            for: assets, targetSize: thumbnailSize, contentMode: .aspectFit, options: thumbnailOptions
        )
    }

    private static func assets(for ids: [String]) -> [PHAsset] {
        guard !ids.isEmpty else { return [] }
        var out: [PHAsset] = []
        PHAsset.fetchAssets(withLocalIdentifiers: ids, options: nil).enumerateObjects { asset, _, _ in
            out.append(asset)
        }
        return out
    }

    /// Thumbnail ~512 px cho phân tích. Nil nếu ảnh chỉ có trên iCloud hoặc lỗi.
    func loadThumbnail(localIdentifier: String) async -> CGImage? {
        await requestImage(localIdentifier: localIdentifier, size: thumbnailSize, options: thumbnailOptions)?.cgImage
    }

    /// Ảnh hiển thị trên UI (giữ orientation của UIImage).
    func loadDisplayImage(localIdentifier: String, side: CGFloat) async -> UIImage? {
        await requestImage(
            localIdentifier: localIdentifier,
            size: CGSize(width: side, height: side),
            options: Self.makeOptions()
        )
    }

    private func requestImage(localIdentifier: String, size: CGSize, options: PHImageRequestOptions) async -> UIImage? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil).firstObject else {
            return nil
        }
        return await withCheckedContinuation { (continuation: CheckedContinuation<UIImage?, Never>) in
            let once = ResumeOnce()
            cachingManager.requestImage(for: asset, targetSize: size, contentMode: .aspectFit, options: options) { image, info in
                // Bỏ qua bản degraded (nếu có); highQualityFormat chỉ nên gọi 1 lần.
                // TODO(Mac): kiểm chất lượng thumbnail và số lần gọi callback khi tắt mạng.
                if (info?[PHImageResultIsDegradedKey] as? Bool) == true { return }
                guard once.claim() else { return }
                continuation.resume(returning: image)
            }
        }
    }

    // MARK: - CGImage -> buffer xám

    /// Vẽ CGImage vào context xám 8 bit (CoreGraphics). TODO(Mac): kiểm hướng ảnh (thumbnail đã xoay đúng chưa).
    static func grayImage(from image: CGImage) -> GrayImage? {
        let w = image.width
        let h = image.height
        guard w > 0, h > 0 else { return nil }
        var pixels = [UInt8](repeating: 0, count: w * h)
        let ok: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let base = buffer.baseAddress,
                  let ctx = CGContext(
                    data: base, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w,
                    space: CGColorSpaceCreateDeviceGray(),
                    bitmapInfo: CGImageAlphaInfo.none.rawValue
                  )
            else { return false }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? GrayImage(pixels: pixels, width: w, height: h) : nil
    }

    // MARK: - Xóa

    /// Xóa qua PhotoKit (hệ thống tự hiện hộp thoại xác nhận, ảnh vào Recently Deleted).
    /// Trả false nếu người dùng bấm hủy.
    func deleteAssets(localIdentifiers: [String]) async throws -> Bool {
        guard !localIdentifiers.isEmpty else { return true }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: localIdentifiers, options: nil)
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets)
            }
            return true
        } catch {
            if let photosError = error as? PHPhotosError, photosError.code == .userCancelled {
                return false
            }
            throw error
        }
    }
}
