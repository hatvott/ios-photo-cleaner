import Foundation
import Photos
import AVFoundation
import CoreGraphics
import UIKit

/// Metadata nhẹ của một ảnh/video (không giữ PHAsset để truyền qua actor an toàn).
struct AssetMeta: Sendable, Hashable {
    let localIdentifier: String
    let kind: MediaKind
    let creationDate: Date?
    let modificationDate: Date?
    let pixelWidth: Int
    let pixelHeight: Int
    /// Thời lượng giây (video); 0 hoặc nil với ảnh.
    let duration: Double?
    let isScreenshot: Bool
    let isFavorite: Bool
    let burstId: String?

    init(
        localIdentifier: String, kind: MediaKind = .image, creationDate: Date?, modificationDate: Date?,
        pixelWidth: Int, pixelHeight: Int, duration: Double? = nil,
        isScreenshot: Bool, isFavorite: Bool = false, burstId: String?
    ) {
        self.localIdentifier = localIdentifier
        self.kind = kind
        self.creationDate = creationDate
        self.modificationDate = modificationDate
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
        self.duration = duration
        self.isScreenshot = isScreenshot
        self.isFavorite = isFavorite
        self.burstId = burstId
    }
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

/// Kết quả lấy thumbnail. Chỉ `.image` là có dữ liệu.
enum ThumbnailResult: @unchecked Sendable {
    case image(CGImage)
    /// Ảnh gốc chỉ nằm trên iCloud, tắt mạng nên không lấy được.
    case inCloud
    /// Lỗi khác hoặc quá thời gian chờ.
    case unavailable
    /// Task bị hủy: KHÔNG được ghi nhận như ảnh lỗi.
    case cancelled
}

/// Kết quả lấy video để phát. Chỉ `.item` là phát được.
enum PlayerItemResult: @unchecked Sendable {
    case item(AVPlayerItem)
    /// Video chỉ nằm trên iCloud, tắt mạng nên không phát được.
    case inCloud
    case unavailable
    case cancelled
}

private enum RawImageResult: @unchecked Sendable {
    case image(UIImage)
    case inCloud
    case unavailable
    case cancelled
}

/// Hộp kết quả một lần cho continuation. `resolve` gọi được từ mọi luồng (callback PhotoKit, hết giờ, hủy Task);
/// chỉ lần đầu có tác dụng, kể cả khi `resolve` đến TRƯỚC lúc continuation được gắn vào (hủy Task sớm).
private final class OneShot<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T, Never>?
    private var value: T?
    private var resolved = false

    func attach(_ c: CheckedContinuation<T, Never>) {
        lock.lock()
        if resolved, let v = value {
            lock.unlock()
            c.resume(returning: v)
            return
        }
        continuation = c
        lock.unlock()
    }

    /// Trả true nếu lần gọi này là lần chốt kết quả.
    @discardableResult
    func resolve(_ v: T) -> Bool {
        lock.lock()
        if resolved {
            lock.unlock()
            return false
        }
        resolved = true
        if let c = continuation {
            continuation = nil
            lock.unlock()
            c.resume(returning: v)
        } else {
            value = v
            lock.unlock()
        }
        return true
    }
}

/// Giữ hành động hủy request PhotoKit (cần requestID có sau khi gọi request) để hủy được kể cả khi lệnh hủy đến trước.
private final class CancelHook: @unchecked Sendable {
    private let lock = NSLock()
    private var action: (() -> Void)?
    private var cancelled = false

    func set(_ a: @escaping () -> Void) {
        lock.lock()
        let already = cancelled
        if !already { action = a }
        lock.unlock()
        if already { a() }
    }

    func cancel() {
        lock.lock()
        cancelled = true
        let a = action
        action = nil
        lock.unlock()
        a?()
    }
}

private final class Flag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func set() {
        lock.lock()
        value = true
        lock.unlock()
    }
    var isSet: Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

private final class ByteCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Int64 = 0
    func add(_ n: Int) {
        lock.lock()
        value += Int64(n)
        lock.unlock()
    }
    var total: Int64 {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

/// PHAsset đã fetch, bọc lại để truyền vào Task con. Chỉ đọc (localIdentifier, gửi cho PHImageManager).
struct AssetRef: @unchecked Sendable {
    let asset: PHAsset
}

/// Truy cập PhotoKit: quyền, liệt kê metadata, thumbnail, dung lượng, xóa.
/// Không nạp ảnh gốc để phân tích, không dùng mạng (isNetworkAccessAllowed = false).
final class PhotoLibraryService: @unchecked Sendable {
    private let cachingManager = PHCachingImageManager()
    private let thumbnailSize: CGSize
    /// Tạo 1 lần, không sửa sau đó.
    private let thumbnailOptions: PHImageRequestOptions

    /// Quá thời gian này mà PhotoKit chưa trả lời thì coi là không đọc được (tránh treo cả lần quét).
    /// GIẢ ĐỊNH 30 giây, chưa đo.
    static let requestTimeout: TimeInterval = 30
    /// Thời gian chờ riêng cho thumbnail phân tích (ảnh ~512 px đọc trên máy): ngắn hơn để một ảnh lỗi không
    /// giữ chỗ lâu. Quá giờ thì ảnh được thử lại ở lần bấm quét sau. GIẢ ĐỊNH 8 giây, chưa đo.
    static let analysisTimeout: TimeInterval = 8
    /// Sau khi chỉ nhận được bản chất lượng thấp, chờ thêm bấy nhiêu rồi coi như ảnh gốc không có trên máy.
    static let degradedGrace: TimeInterval = 2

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

    /// Mọi ảnh và video app được phép thấy. Với quyền Limited, chỉ gồm ảnh người dùng đã chọn.
    func fetchAllMetas() -> [AssetMeta] {
        let options = PHFetchOptions()
        options.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: true)]
        // Không đặt predicate mediaType: lấy cả ảnh và video, lọc ở meta(from:). Bỏ audio và loại lạ.
        let result = PHAsset.fetchAssets(with: options)
        var metas: [AssetMeta] = []
        metas.reserveCapacity(result.count)
        var start = 0
        while start < result.count {
            let end = min(result.count, start + Self.metaBatchSize)
            autoreleasepool {
                let assets = result.objects(at: IndexSet(integersIn: start..<end))
                for asset in assets {
                    if let m = Self.meta(from: asset) { metas.append(m) }
                }
            }
            start = end
        }
        return metas
    }

    /// Metadata theo danh sách id (dùng cho quét tăng dần). Bỏ qua id không còn hoặc không phải ảnh/video.
    func fetchMetas(localIdentifiers: [String]) -> [AssetMeta] {
        guard !localIdentifiers.isEmpty else { return [] }
        var metas: [AssetMeta] = []
        var start = 0
        while start < localIdentifiers.count {
            let end = min(localIdentifiers.count, start + Self.metaBatchSize)
            let chunk = Array(localIdentifiers[start..<end])
            let result = PHAsset.fetchAssets(withLocalIdentifiers: chunk, options: nil)
            result.enumerateObjects { asset, _, _ in
                if let m = Self.meta(from: asset) { metas.append(m) }
            }
            start = end
        }
        return metas
    }

    private static func meta(from asset: PHAsset) -> AssetMeta? {
        let kind: MediaKind
        switch asset.mediaType {
        case .image: kind = .image
        case .video: kind = .video
        default: return nil
        }
        return AssetMeta(
            localIdentifier: asset.localIdentifier,
            kind: kind,
            creationDate: asset.creationDate,
            modificationDate: asset.modificationDate,
            pixelWidth: asset.pixelWidth,
            pixelHeight: asset.pixelHeight,
            duration: kind == .video ? asset.duration : nil,
            isScreenshot: kind == .image && asset.mediaSubtypes.contains(.photoScreenshot),
            isFavorite: asset.isFavorite,
            // TODO(Mac): kiểm burstIdentifier có đủ dùng để gom burst không.
            burstId: asset.burstIdentifier
        )
    }

    // MARK: - Thumbnail

    /// Fetch PHAsset của cả lô trong 1 truy vấn. Gọi `fetchAssets` riêng cho từng ảnh là 1 truy vấn chỉ mục Photos
    /// mỗi ảnh, các luồng quét tranh nhau khóa của thư viện. Id không còn thì không có trong kết quả.
    func fetchAssetRefs(localIdentifiers: [String]) -> [String: AssetRef] {
        var map = [String: AssetRef](minimumCapacity: localIdentifiers.count)
        var start = 0
        while start < localIdentifiers.count {
            let end = min(localIdentifiers.count, start + Self.metaBatchSize)
            let result = PHAsset.fetchAssets(withLocalIdentifiers: Array(localIdentifiers[start..<end]), options: nil)
            result.enumerateObjects { asset, _, _ in map[asset.localIdentifier] = AssetRef(asset: asset) }
            start = end
        }
        return map
    }

    /// Thumbnail ~512 px cho phân tích, phân biệt "chỉ có trên iCloud", "lỗi" và "bị hủy".
    /// `asset`: PHAsset đã fetch theo lô (nil thì tự fetch theo id).
    func loadThumbnailResult(localIdentifier: String, asset: AssetRef? = nil) async -> ThumbnailResult {
        switch await rawRequest(
            localIdentifier: localIdentifier, prefetched: asset?.asset, size: thumbnailSize, options: thumbnailOptions,
            timeout: Self.analysisTimeout, onTimeout: { ScanMetrics.shared.addTimeout() }
        ) {
        case .image(let image):
            if let cg = image.cgImage { return .image(cg) }
            return .unavailable
        case .inCloud: return .inCloud
        case .unavailable: return .unavailable
        case .cancelled: return .cancelled
        }
    }

    /// Nil nếu ảnh chỉ có trên iCloud, lỗi hoặc bị hủy.
    func loadThumbnail(localIdentifier: String, asset: AssetRef? = nil) async -> CGImage? {
        if case .image(let cg) = await loadThumbnailResult(localIdentifier: localIdentifier, asset: asset) { return cg }
        return nil
    }

    /// Ảnh hiển thị trên UI (giữ orientation của UIImage).
    func loadDisplayImage(localIdentifier: String, side: CGFloat) async -> UIImage? {
        let raw = await rawRequest(
            localIdentifier: localIdentifier,
            size: CGSize(width: side, height: side),
            options: Self.makeOptions()
        )
        if case .image(let image) = raw { return image }
        return nil
    }

    private func rawRequest(
        localIdentifier: String, prefetched: PHAsset? = nil, size: CGSize, options: PHImageRequestOptions,
        timeout: TimeInterval = PhotoLibraryService.requestTimeout,
        onTimeout: (@Sendable () -> Void)? = nil
    ) async -> RawImageResult {
        guard let asset = prefetched ?? PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil).firstObject else {
            return .unavailable
        }
        let manager = cachingManager
        let hook = CancelHook()
        let shot = OneShot<RawImageResult>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<RawImageResult, Never>) in
                shot.attach(continuation)
                let sawDegraded = Flag()
                let id = manager.requestImage(for: asset, targetSize: size, contentMode: .aspectFit, options: options) { image, info in
                    if (info?[PHImageCancelledKey] as? Bool) == true { shot.resolve(.cancelled); return }
                    // Bản degraded có ảnh: chờ bản đầy đủ. highQualityFormat chỉ nên gọi 1 lần.
                    // TODO(Mac): kiểm chất lượng thumbnail và số lần gọi callback khi tắt mạng.
                    if (info?[PHImageResultIsDegradedKey] as? Bool) == true, image != nil {
                        sawDegraded.set()
                        // highQualityFormat thường chỉ gọi 1 lần: không chờ hết giờ cho ảnh chỉ có trên iCloud.
                        DispatchQueue.global().asyncAfter(deadline: .now() + Self.degradedGrace) {
                            if shot.resolve(.inCloud) { hook.cancel() }
                        }
                        return
                    }
                    if let image { shot.resolve(.image(image)); return }
                    let inCloud = (info?[PHImageResultIsInCloudKey] as? Bool) == true
                    shot.resolve(inCloud ? .inCloud : .unavailable)
                }
                hook.set { manager.cancelImageRequest(id) }
                // Hết giờ: chốt kết quả TRƯỚC khi hủy request để callback "cancelled" đến sau không thắng cuộc đua
                // (tránh ảnh quá hạn bị coi là "bị hủy" rồi quét lại vô hạn). Chỉ có bản degraded mà không có bản đủ
                // (không được tải mạng) nghĩa là ảnh gốc nằm trên iCloud.
                DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                    if shot.resolve(sawDegraded.isSet ? .inCloud : .unavailable) { onTimeout?() }
                    hook.cancel()
                }
            }
        } onCancel: {
            // Hủy Task: trả ngay (không chờ callback PhotoKit, vốn không bảo đảm được gọi sau cancelImageRequest).
            shot.resolve(.cancelled)
            hook.cancel()
        }
    }

    // MARK: - Phát video

    /// AVPlayerItem để phát bản trên máy; không tải từ iCloud.
    func loadPlayerItem(localIdentifier: String) async -> PlayerItemResult {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil).firstObject,
              asset.mediaType == .video
        else { return .unavailable }
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .automatic
        let hook = CancelHook()
        let shot = OneShot<PlayerItemResult>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<PlayerItemResult, Never>) in
                shot.attach(continuation)
                let id = PHImageManager.default().requestPlayerItem(forVideo: asset, options: options) { item, info in
                    if let item { shot.resolve(.item(item)); return }
                    let inCloud = (info?[PHImageResultIsInCloudKey] as? Bool) == true
                    shot.resolve(inCloud ? .inCloud : .unavailable)
                }
                hook.set { PHImageManager.default().cancelImageRequest(id) }
                DispatchQueue.global().asyncAfter(deadline: .now() + Self.requestTimeout) {
                    shot.resolve(.unavailable)
                    hook.cancel()
                }
            }
        } onCancel: {
            shot.resolve(.cancelled)
            hook.cancel()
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

    // MARK: - Dung lượng

    /// Dung lượng video (byte) bằng API có tài liệu: requestAVAsset -> AVURLAsset.url -> fileSizeKey.
    /// Trả nil khi không có URL tệp (video quay chậm, video đã chỉnh sửa trả AVComposition) hoặc video chỉ có trên iCloud:
    /// khi đó nơi gọi dùng `SizeEstimator` và đánh dấu "ước tính".
    /// KHÔNG dùng KVC "fileSize" trên PHAssetResource (khóa không công bố, rủi ro App Review).
    /// TODO(Mac): kiểm version .original có trả AVURLAsset cho video thường; đo tỷ lệ video rơi vào ước tính.
    func videoFileSize(localIdentifier: String) async -> Int64? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil).firstObject,
              asset.mediaType == .video
        else { return nil }
        let options = PHVideoRequestOptions()
        options.isNetworkAccessAllowed = false
        options.deliveryMode = .highQualityFormat
        options.version = .original
        let hook = CancelHook()
        let shot = OneShot<Int64?>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Int64?, Never>) in
                shot.attach(continuation)
                let id = PHImageManager.default().requestAVAsset(forVideo: asset, options: options) { avAsset, _, _ in
                    guard let url = (avAsset as? AVURLAsset)?.url,
                          let size = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize
                    else { shot.resolve(nil); return }
                    shot.resolve(Int64(size))
                }
                hook.set { PHImageManager.default().cancelImageRequest(id) }
                DispatchQueue.global().asyncAfter(deadline: .now() + Self.requestTimeout) {
                    shot.resolve(nil)
                    hook.cancel()
                }
            }
        } onCancel: {
            // Nơi gọi phải kiểm Task.isCancelled sau await: nil do hủy KHÔNG phải "không đọc được".
            shot.resolve(nil)
            hook.cancel()
        }
    }

    /// Dung lượng ảnh chính xác bằng cách đếm byte của resource gốc (và bản chỉnh sửa nếu có) qua
    /// PHAssetResourceManager.requestData (API có tài liệu, không nạp cả tệp vào RAM, không dùng mạng).
    /// Phải ĐỌC hết tệp nên chậm: chỉ gọi lười cho ảnh có trong kết quả. Nil nếu ảnh chỉ có trên iCloud hoặc lỗi.
    /// TODO(Mac): đo thời gian mỗi ảnh; chậm thì chỉ tinh chỉnh ảnh người dùng chọn.
    func imageFileSize(localIdentifier: String) async -> Int64? {
        guard let asset = PHAsset.fetchAssets(withLocalIdentifiers: [localIdentifier], options: nil).firstObject
        else { return nil }
        let targets = PHAssetResource.assetResources(for: asset).filter { $0.type == .photo || $0.type == .fullSizePhoto }
        guard !targets.isEmpty else { return nil }
        var total: Int64 = 0
        for resource in targets {
            guard let n = await readLength(of: resource) else { return nil }
            total += n
        }
        return total
    }

    private func readLength(of resource: PHAssetResource) async -> Int64? {
        let hook = CancelHook()
        let shot = OneShot<Int64?>()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { (continuation: CheckedContinuation<Int64?, Never>) in
                shot.attach(continuation)
                let options = PHAssetResourceRequestOptions()
                options.isNetworkAccessAllowed = false
                let counter = ByteCounter()
                let manager = PHAssetResourceManager.default()
                let id = manager.requestData(
                    for: resource, options: options,
                    dataReceivedHandler: { data in counter.add(data.count) },
                    completionHandler: { error in shot.resolve(error == nil ? counter.total : nil) }
                )
                hook.set { manager.cancelDataRequest(id) }
                DispatchQueue.global().asyncAfter(deadline: .now() + Self.requestTimeout) {
                    shot.resolve(nil)
                    hook.cancel()
                }
            }
        } onCancel: {
            shot.resolve(nil)
            hook.cancel()
        }
    }

    // MARK: - Xóa

    /// Trong `localIdentifiers`, các ảnh HIỆN đang là yêu thích (đọc lại từ PhotoKit, không dùng kết quả quét cũ).
    func currentFavoriteIdentifiers(in localIdentifiers: [String]) -> Set<String> {
        guard !localIdentifiers.isEmpty else { return [] }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: localIdentifiers, options: nil)
        var favorites = Set<String>()
        assets.enumerateObjects { asset, _, _ in
            if asset.isFavorite { favorites.insert(asset.localIdentifier) }
        }
        return favorites
    }

    /// Xóa qua PhotoKit (hệ thống tự hiện hộp thoại xác nhận, ảnh vào Recently Deleted).
    /// Trả nil nếu người dùng bấm hủy; không thì tập id THẬT SỰ bị xóa lần này. Id không còn trong thư viện
    /// (đã xóa ở app khác, hoặc nằm ngoài vùng Limited) không nằm trong tập trả về: nơi gọi không được tính chúng
    /// vào hạn mức ngày hay dung lượng đã giải phóng.
    func deleteAssets(localIdentifiers: [String]) async throws -> Set<String>? {
        guard !localIdentifiers.isEmpty else { return [] }
        let assets = PHAsset.fetchAssets(withLocalIdentifiers: localIdentifiers, options: nil)
        var existing = Set<String>()
        assets.enumerateObjects { asset, _, _ in existing.insert(asset.localIdentifier) }
        guard !existing.isEmpty else { return [] }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetChangeRequest.deleteAssets(assets)
            }
            return existing
        } catch {
            if let photosError = error as? PHPhotosError, photosError.code == .userCancelled {
                return nil
            }
            throw error
        }
    }
}
